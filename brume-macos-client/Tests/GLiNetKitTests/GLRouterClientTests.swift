import XCTest
@testable import GLiNetKit

/// Scripted transport: returns canned JSON bodies in order and records every
/// request for later assertions.
final class MockTransport: GLTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var scriptedResponses: [String]
    private(set) var requests: [[String: Any]] = []

    init(responses: [String]) {
        self.scriptedResponses = responses
    }

    func post(_ body: Data, to url: URL) async throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        if let object = try JSONSerialization.jsonObject(with: body) as? [String: Any] {
            requests.append(object)
        }
        guard !scriptedResponses.isEmpty else {
            throw GLError.invalidResponse
        }
        return Data(scriptedResponses.removeFirst().utf8)
    }
}

final class GLRouterClientTests: XCTestCase {
    private let challengeResponse = #"{"jsonrpc":"2.0","id":1,"result":{"alg":1,"salt":"abcd1234","nonce":"8f1c2a"}}"#
    private let loginResponse = #"{"jsonrpc":"2.0","id":2,"result":{"sid":"SID123"}}"#
    private let accessDeniedResponse = #"{"jsonrpc":"2.0","id":3,"error":{"code":-32000,"message":"Access denied"}}"#

    private func makeClient(responses: [String]) -> (GLRouterClient, MockTransport) {
        let transport = MockTransport(responses: responses)
        let client = GLRouterClient(
            baseURL: URL(string: "https://192.168.8.1")!,
            username: "root",
            transport: transport
        )
        return (client, transport)
    }

    func testLoginSendsChallengeThenHashedCredentials() async throws {
        let (client, transport) = makeClient(responses: [challengeResponse, loginResponse])
        try await client.login(password: "secret123")

        let loggedIn = await client.isLoggedIn
        XCTAssertTrue(loggedIn)
        XCTAssertEqual(transport.requests.count, 2)

        XCTAssertEqual(transport.requests[0]["method"] as? String, "challenge")
        let challengeParams = transport.requests[0]["params"] as? [String: Any]
        XCTAssertEqual(challengeParams?["username"] as? String, "root")

        XCTAssertEqual(transport.requests[1]["method"] as? String, "login")
        let loginParams = transport.requests[1]["params"] as? [String: Any]
        XCTAssertEqual(loginParams?["username"] as? String, "root")
        XCTAssertEqual(loginParams?["hash"] as? String, "9b7f4adaf8de625bedc56b8e4d8054ed")
    }

    func testCallUsesPositionalSidModuleMethodParams() async throws {
        let (client, transport) = makeClient(responses: [
            challengeResponse,
            loginResponse,
            #"{"jsonrpc":"2.0","id":3,"result":{"uptime":120}}"#,
        ])
        try await client.login(password: "secret123")
        let result = try await client.call("system", "get_status")

        XCTAssertEqual(result["uptime"].intValue, 120)
        let params = transport.requests[2]["params"] as? [Any]
        XCTAssertEqual(params?.count, 4)
        XCTAssertEqual(params?[0] as? String, "SID123")
        XCTAssertEqual(params?[1] as? String, "system")
        XCTAssertEqual(params?[2] as? String, "get_status")
        XCTAssertNotNil(params?[3] as? [String: Any])
    }

    func testCallBeforeLoginThrows() async {
        let (client, _) = makeClient(responses: [])
        do {
            _ = try await client.call("system", "get_status")
            XCTFail("Expected notLoggedIn")
        } catch let error as GLError {
            XCTAssertEqual(error, .notLoggedIn)
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testExpiredSessionTriggersOneRelogin() async throws {
        let (client, transport) = makeClient(responses: [
            challengeResponse,
            loginResponse,
            accessDeniedResponse,
            #"{"jsonrpc":"2.0","id":4,"result":{"alg":1,"salt":"abcd1234","nonce":"8f1c2a"}}"#,
            #"{"jsonrpc":"2.0","id":5,"result":{"sid":"SID456"}}"#,
            #"{"jsonrpc":"2.0","id":6,"result":{"ok":true}}"#,
        ])
        try await client.login(password: "secret123")
        let result = try await client.call("system", "get_status")

        XCTAssertEqual(result["ok"].boolValue, true)
        XCTAssertEqual(transport.requests.count, 6)
        let retriedParams = transport.requests[5]["params"] as? [Any]
        XCTAssertEqual(retriedParams?[0] as? String, "SID456")
    }

    func testNonAuthErrorsSurfaceAsRPCError() async throws {
        let (client, _) = makeClient(responses: [
            challengeResponse,
            loginResponse,
            #"{"jsonrpc":"2.0","id":3,"error":{"code":-32601,"message":"Method not found"}}"#,
        ])
        try await client.login(password: "secret123")
        do {
            _ = try await client.call("nope", "nothing")
            XCTFail("Expected rpc error")
        } catch let error as GLError {
            XCTAssertEqual(error, .rpc(code: -32601, message: "Method not found"))
        }
    }

    func testJSONValueCoercions() {
        XCTAssertEqual(JSONValue.string("42").intValue, 42)
        XCTAssertEqual(JSONValue.number(1).boolValue, true)
        XCTAssertEqual(JSONValue.string("on").boolValue, true)
        XCTAssertEqual(JSONValue.string("off").boolValue, false)
        XCTAssertEqual(JSONValue.number(7).stringValue, "7")

        let tree: JSONValue = [
            "system": ["info": ["firmware_version": "4.8.2"]],
            "list": [["uptime": 99]],
        ]
        XCTAssertEqual(tree.firstValue(forKey: "firmware_version")?.stringValue, "4.8.2")
        XCTAssertEqual(tree.firstValue(forKey: "uptime")?.intValue, 99)
        XCTAssertNil(tree.firstValue(forKey: "absent"))
    }
}
