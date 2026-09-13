import XCTest
@testable import GLiNetKit

/// Vectors generated with `openssl passwd -1|-5|-6 -salt <salt> <password>`
/// (OpenSSL 3.0.13). See scripts in the design notes for regeneration.
final class UnixCryptTests: XCTestCase {
    struct Vector {
        let password: String
        let salt: String
        let expected: String
    }

    func testMd5CryptVectors() {
        let vectors: [Vector] = [
            Vector(password: "secret123", salt: "abcd1234", expected: "$1$abcd1234$/dQdWjdbsvfWVHERvAR8E."),
            Vector(password: "secret123", salt: "Xj3.zQ/9", expected: "$1$Xj3.zQ/9$bz1RQLahhyo7hfEizWwbV0"),
            Vector(password: "a", salt: "s", expected: "$1$s$TnTS2d.76xCjLeeIhMx3L0"),
            Vector(password: "p@ssw0rd!Very-Long-Password-2026", salt: "saltsalt", expected: "$1$saltsalt$Wt8USYkWwjasOQeSVnC.j0"),
            Vector(password: "goodlife", salt: "Xj3.zQ/9", expected: "$1$Xj3.zQ/9$NxNHQ36q2A60b34PVHpKx/"),
            Vector(password: "1234567890abcdef", salt: "s", expected: "$1$s$SD5lWZGkuIegT7SHD4R631"),
            Vector(password: "pässwörd£", salt: "abcd1234", expected: "$1$abcd1234$qwdoczyGNuhiPFNb7hFV7."),
        ]
        for vector in vectors {
            XCTAssertEqual(UnixCrypt.hash(password: vector.password, salt: vector.salt, algorithm: .md5Crypt), vector.expected)
        }
    }

    func testSha256CryptVectors() {
        let vectors: [Vector] = [
            Vector(password: "secret123", salt: "abcd1234", expected: "$5$abcd1234$ZT0A.VZHpWfPUS.jBfK7qIF7lN.O/i5gYzHkjTuUmG8"),
            Vector(password: "secret123", salt: "Xj3.zQ/9", expected: "$5$Xj3.zQ/9$xXBHkXW9RX5kkG.eO4uQ4.6HCdxbmY11.JqPfzKz0T."),
            Vector(password: "a", salt: "s", expected: "$5$s$qgP3B1D0m82PjqmN9fAYcv/rBMS9t2tLp7NrzhQCCyC"),
            Vector(password: "p@ssw0rd!Very-Long-Password-2026", salt: "saltsalt", expected: "$5$saltsalt$9uIs87.H7/mlVkqMq9IULOsDR7RjKGFp5n/asVFGCM1"),
            Vector(password: "goodlife", salt: "Xj3.zQ/9", expected: "$5$Xj3.zQ/9$40xph1V8zA2T.Sv6BjwAyInTU5dzUaSNxzSayGYyEg7"),
            Vector(password: "1234567890abcdef", salt: "s", expected: "$5$s$XxsDc0wFs2cZUNMfldrqGtVtBAe9bQr69L1ljyGnSkA"),
            Vector(password: "pässwörd£", salt: "abcd1234", expected: "$5$abcd1234$OVzKs28Bzcz2a7L.NPLu64oe77NC0z0uPVNlxfP87k4"),
        ]
        for vector in vectors {
            XCTAssertEqual(UnixCrypt.hash(password: vector.password, salt: vector.salt, algorithm: .sha256Crypt), vector.expected)
        }
    }

    func testSha512CryptVectors() {
        let vectors: [Vector] = [
            Vector(password: "secret123", salt: "abcd1234", expected: "$6$abcd1234$z1mQCz9yFPrLupy.yrDkC5wXpRWn9XBpX.RX11pYVRwSTAWjjndpS8XrbbdEYAhyazxA844XgU7afWVxyZRyB."),
            Vector(password: "secret123", salt: "Xj3.zQ/9", expected: "$6$Xj3.zQ/9$CYZu3x1.ScTq1r29gtaLkHB1s9xD/trJq41ptCvJXtCBe17sQ0qWx7gE0bhK/.gB1/s70VUW7z9FGyvcvsbeV1"),
            Vector(password: "a", salt: "s", expected: "$6$s$OLVXgZEq4nUOMQHgvkWpsQlLxqSDvtVeUHgTshlKB5dG54bRawyIsWYkx6goXnC06BU0/38CkjhM1OkKDZRFK0"),
            Vector(password: "p@ssw0rd!Very-Long-Password-2026", salt: "saltsalt", expected: "$6$saltsalt$uXx2MwtCVMm2Q1RIfOcDSiKLbrb/9myvDzKHwhq1sKqGCf0y8ar3OdixpyMmdixtYRVE9HnbJOQD1yiDlIyLH1"),
            Vector(password: "goodlife", salt: "Xj3.zQ/9", expected: "$6$Xj3.zQ/9$k3r28e7DWovWFDSyU/7qlNIP3Jc.KopY3/KlqPYPv.yMng9oyDyAT4yfTACsWHYzCPZ2.lg3/tfbAEFm4HTs10"),
            Vector(password: "1234567890abcdef", salt: "s", expected: "$6$s$Nia3iVZ91uYwf51yCCzyIb1TCUqYUsiEhuWYyjo/8rFNn5Rq5o83m0QaIt19NiWXGjv9JUG1R54bZYwbew1hU1"),
            Vector(password: "pässwörd£", salt: "abcd1234", expected: "$6$abcd1234$2dW33iXnZwawEJ18wN91cM0WjOwLyz0l.4SpQtvjLLh2g0sZv4oNLzdtl4oaxHe3sQBBnMtx9lnwLa1l9gEqG0"),
        ]
        for vector in vectors {
            XCTAssertEqual(UnixCrypt.hash(password: vector.password, salt: vector.salt, algorithm: .sha512Crypt), vector.expected)
        }
    }

}
