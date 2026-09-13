import Foundation
import CryptoKit

/// Parsed result of the JSON-RPC `challenge` method.
public struct Challenge: Sendable, Equatable {
    public let algorithm: CryptAlgorithm
    public let salt: String
    public let nonce: String
    /// Firmware ≥ 4.8 may announce the digest used for the final login hash
    /// (e.g. "sha-256"). Absent on older firmware, which uses MD5.
    public let hashMethod: String?

    public init(algorithm: CryptAlgorithm, salt: String, nonce: String, hashMethod: String? = nil) {
        self.algorithm = algorithm
        self.salt = salt
        self.nonce = nonce
        self.hashMethod = hashMethod
    }

    public init(json: JSONValue) throws {
        guard let salt = json["salt"].stringValue, let nonce = json["nonce"].stringValue else {
            throw GLError.invalidResponse
        }
        // `alg` arrives as a number on some firmware and a string on others.
        let algorithmRaw = json["alg"].stringValue ?? "1"
        self.init(
            algorithm: CryptAlgorithm(rawValue: algorithmRaw) ?? .md5Crypt,
            salt: salt,
            nonce: nonce,
            hashMethod: json["hash-method"].stringValue ?? json["hash_method"].stringValue
        )
    }
}

/// Builds the `hash` parameter for the `login` method:
///
///     cipher = crypt(password, "$alg$salt")        // shadow-style hash
///     hash   = digest("username:cipher:nonce")     // MD5 hex, or the
///                                                  // challenge's hash-method
public enum LoginHasher {
    public static func loginHash(username: String, password: String, challenge: Challenge) -> String {
        let cipher = UnixCrypt.hash(password: password, salt: challenge.salt, algorithm: challenge.algorithm)
        let material = Data("\(username):\(cipher):\(challenge.nonce)".utf8)
        if let method = challenge.hashMethod, method.replacingOccurrences(of: "-", with: "").lowercased().contains("sha256") {
            return SHA256.hash(data: material).hexString
        }
        return Insecure.MD5.hash(data: material).hexString
    }
}

extension Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
