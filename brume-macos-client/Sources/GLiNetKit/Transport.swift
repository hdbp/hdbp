import Foundation
import CryptoKit
import Security

/// Abstraction over the HTTP layer so GLRouterClient can be tested with a
/// mock and, later, tunnelled (e.g. over an SSH port-forward).
public protocol GLTransport: Sendable {
    func post(_ body: Data, to url: URL) async throws -> Data
}

/// URLSession-based transport with trust-on-first-use certificate pinning.
///
/// GL.iNet routers serve the admin API over HTTPS with a self-signed
/// certificate out of the box, so system trust evaluation fails on a factory
/// device. Policy implemented here:
///   1. If the system trusts the chain (user installed a real cert), accept.
///   2. Else, if the leaf certificate's SHA-256 fingerprint equals the pinned
///      one, accept.
///   3. Else reject; the thrown `GLError.untrustedServerCertificate` carries
///      the observed fingerprint so the app can ask the user to pin it.
public final class URLSessionTransport: NSObject, GLTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var pinnedFingerprint: String?
    private var lastObservedFingerprint: String?
    private var session: URLSession!

    public init(pinnedSHA256Fingerprint: String? = nil) {
        self.pinnedFingerprint = pinnedSHA256Fingerprint?.lowercased()
        super.init()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        self.session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    public func pin(fingerprintSHA256: String?) {
        lock.lock()
        pinnedFingerprint = fingerprintSHA256?.lowercased()
        lock.unlock()
    }

    public func post(_ body: Data, to url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw GLError.httpStatus(http.statusCode)
            }
            return data
        } catch let error as URLError where error.code == .cancelled || error.code == .serverCertificateUntrusted {
            lock.lock()
            let fingerprint = lastObservedFingerprint
            lock.unlock()
            if let fingerprint {
                throw GLError.untrustedServerCertificate(fingerprintSHA256: fingerprint)
            }
            throw error
        }
    }
}

extension URLSessionTransport: URLSessionDelegate {
    public func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let fingerprint = Self.sha256Fingerprint(of: trust)
        lock.lock()
        lastObservedFingerprint = fingerprint
        let pinned = pinnedFingerprint
        lock.unlock()

        var evaluationError: CFError?
        if SecTrustEvaluateWithError(trust, &evaluationError) {
            completionHandler(.useCredential, URLCredential(trust: trust))
            return
        }
        if let pinned, let fingerprint, pinned == fingerprint {
            completionHandler(.useCredential, URLCredential(trust: trust))
            return
        }
        completionHandler(.cancelAuthenticationChallenge, nil)
    }

    static func sha256Fingerprint(of trust: SecTrust) -> String? {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first else {
            return nil
        }
        let der = SecCertificateCopyData(leaf) as Data
        return SHA256.hash(data: der).hexString
    }
}
