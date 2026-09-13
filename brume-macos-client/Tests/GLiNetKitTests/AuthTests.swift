import XCTest
@testable import GLiNetKit

/// Expected values computed independently with openssl + python hashlib:
///   cipher(alg 1) = openssl passwd -1 -salt abcd1234 secret123
///   hash          = md5("root:<cipher>:8f1c2a") or sha256 of the same.
final class AuthTests: XCTestCase {
    func testChallengeParsing() throws {
        let json: JSONValue = [
            "alg": 1,
            "salt": "abcd1234",
            "nonce": "8f1c2a",
        ]
        let challenge = try Challenge(json: json)
        XCTAssertEqual(challenge.algorithm, .md5Crypt)
        XCTAssertEqual(challenge.salt, "abcd1234")
        XCTAssertEqual(challenge.nonce, "8f1c2a")
        XCTAssertNil(challenge.hashMethod)
    }

    func testChallengeParsingWithStringAlgAndHashMethod() throws {
        let json: JSONValue = [
            "alg": "5",
            "salt": "abcd1234",
            "nonce": "8f1c2a",
            "hash-method": "sha-256",
        ]
        let challenge = try Challenge(json: json)
        XCTAssertEqual(challenge.algorithm, .sha256Crypt)
        XCTAssertEqual(challenge.hashMethod, "sha-256")
    }

    func testChallengeParsingRejectsMissingSalt() {
        XCTAssertThrowsError(try Challenge(json: ["nonce": "x"]))
    }

    func testLoginHashMD5Method() {
        let challenge = Challenge(algorithm: .md5Crypt, salt: "abcd1234", nonce: "8f1c2a")
        let hash = LoginHasher.loginHash(username: "root", password: "secret123", challenge: challenge)
        XCTAssertEqual(hash, "9b7f4adaf8de625bedc56b8e4d8054ed")
    }

    func testLoginHashSHA256Method() {
        let challenge = Challenge(algorithm: .md5Crypt, salt: "abcd1234", nonce: "8f1c2a", hashMethod: "sha-256")
        let hash = LoginHasher.loginHash(username: "root", password: "secret123", challenge: challenge)
        XCTAssertEqual(hash, "7cac96f0cb4ab7e47da5ca50e3700cd870c1f9edd3d389382250319f459dd7e2")
    }

    func testLoginHashWithSHA256CryptCipher() {
        let challenge = Challenge(algorithm: .sha256Crypt, salt: "abcd1234", nonce: "8f1c2a")
        let hash = LoginHasher.loginHash(username: "root", password: "secret123", challenge: challenge)
        XCTAssertEqual(hash, "d6bf58e2cdc9cef2709195ad3d8e20eb")
    }
}
