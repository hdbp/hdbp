import Foundation

/// JSON-RPC client for GL.iNet firmware 4.x (Brume 3 / GL-MT5000 and any
/// other 4.x device). One instance per router; all state (sid, request ids,
/// cached credentials for re-login) is actor-isolated.
///
/// Protocol summary (endpoint `https://<router>/rpc`, JSON-RPC 2.0):
///   challenge {username}            → {alg, salt, nonce[, hash-method]}
///   login     {username, hash}      → {sid}
///   call      [sid, module, method, {args}]
///   alive     {sid}
///   logout    {sid}
/// Error -32000 means the sid is invalid or expired.
public actor GLRouterClient {
    public let baseURL: URL
    public let username: String

    private let transport: GLTransport
    private var nextRequestID = 1
    private var sid: String?
    private var cachedPassword: String?

    public var isLoggedIn: Bool { sid != nil }

    /// - Parameter baseURL: scheme + host, e.g. `https://192.168.8.1`.
    public init(baseURL: URL, username: String = "root", transport: GLTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.username = username
        self.transport = transport
    }

    private var rpcURL: URL { baseURL.appendingPathComponent("rpc") }

    // MARK: - Session lifecycle

    public func login(password: String) async throws {
        cachedPassword = password
        let challengeResult = try await rpc("challenge", params: .object(["username": .string(username)]))
        let challenge = try Challenge(json: challengeResult)
        let hash = LoginHasher.loginHash(username: username, password: password, challenge: challenge)
        let loginResult = try await rpc("login", params: .object([
            "username": .string(username),
            "hash": .string(hash),
        ]))
        guard let sid = loginResult["sid"].stringValue else {
            throw GLError.invalidResponse
        }
        self.sid = sid
    }

    /// True while the router still accepts the current sid.
    public func alive() async -> Bool {
        guard let sid else { return false }
        return (try? await rpc("alive", params: .object(["sid": .string(sid)]))) != nil
    }

    public func logout() async {
        if let sid {
            _ = try? await rpc("logout", params: .object(["sid": .string(sid)]))
        }
        sid = nil
        cachedPassword = nil
    }

    // MARK: - API calls

    /// Invoke `<module>.<method>` on the router, transparently re-logging in
    /// once if the session has expired.
    @discardableResult
    public func call(_ module: String, _ method: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        do {
            return try await rawCall(module, method, args)
        } catch GLError.sessionExpired {
            guard let password = cachedPassword else { throw GLError.sessionExpired }
            try await login(password: password)
            return try await rawCall(module, method, args)
        }
    }

    private func rawCall(_ module: String, _ method: String, _ args: [String: JSONValue]) async throws -> JSONValue {
        guard let sid else { throw GLError.notLoggedIn }
        return try await rpc("call", params: .array([
            .string(sid), .string(module), .string(method), .object(args),
        ]))
    }

    // MARK: - JSON-RPC plumbing

    private func rpc(_ method: String, params: JSONValue) async throws -> JSONValue {
        let request = RPCRequest(id: consumeRequestID(), method: method, params: params)
        let body = try JSONEncoder().encode(request)
        let data = try await transport.post(body, to: rpcURL)
        let response: RPCResponse
        do {
            response = try JSONDecoder().decode(RPCResponse.self, from: data)
        } catch {
            throw GLError.invalidResponse
        }
        if let error = response.error {
            if error.code == -32000 {
                sid = nil
                throw GLError.sessionExpired
            }
            throw GLError.rpc(code: error.code, message: error.message ?? "unknown")
        }
        return response.result ?? .null
    }

    private func consumeRequestID() -> Int {
        defer { nextRequestID += 1 }
        return nextRequestID
    }
}
