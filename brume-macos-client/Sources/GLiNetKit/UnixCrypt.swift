import Foundation
import CryptoKit

/// Password-hashing scheme announced by the router in the `challenge`
/// response (`alg` field). Values match the crypt(3) prefix digits.
public enum CryptAlgorithm: String, Sendable, CaseIterable {
    case md5Crypt = "1"
    case sha256Crypt = "5"
    case sha512Crypt = "6"
}

/// Pure-Swift crypt(3) schemes used by GL.iNet's challenge/login handshake.
/// The router stores the admin password as a shadow-style hash and expects the
/// client to reproduce it locally from the salt it hands out — so a client
/// must implement md5-crypt (and its SHA-2 siblings), not plain MD5/SHA.
///
/// Reference: Poul-Henning Kamp's md5-crypt and Ulrich Drepper's sha-crypt.
/// Test vectors in UnixCryptTests were generated with `openssl passwd`.
public enum UnixCrypt {
    public static func hash(password: String, salt: String, algorithm: CryptAlgorithm) -> String {
        let passwordBytes = Array(password.utf8)
        let saltBytes = Array(salt.utf8)
        switch algorithm {
        case .md5Crypt:
            return md5Crypt(password: passwordBytes, salt: saltBytes)
        case .sha256Crypt:
            return shaCrypt(SHA256.self, prefix: "$5$", password: passwordBytes, salt: saltBytes)
        case .sha512Crypt:
            return shaCrypt(SHA512.self, prefix: "$6$", password: passwordBytes, salt: saltBytes)
        }
    }

    // MARK: - md5-crypt ($1$)

    private static func md5Crypt(password: [UInt8], salt: [UInt8]) -> String {
        var context = Insecure.MD5()
        context.update(data: Data(password))
        context.update(data: Data("$1$".utf8))
        context.update(data: Data(salt))

        var alternate = Insecure.MD5()
        alternate.update(data: Data(password + salt + password))
        let alternateDigest = Array(alternate.finalize())

        var fill = [UInt8]()
        fill.reserveCapacity(password.count)
        for index in 0..<password.count {
            fill.append(alternateDigest[index % 16])
        }
        context.update(data: Data(fill))

        var bits = password.count
        while bits > 0 {
            let byte: [UInt8] = (bits & 1 == 1) ? [0] : [password[0]]
            context.update(data: Data(byte))
            bits >>= 1
        }

        var intermediate = Array(context.finalize())
        for round in 0..<1000 {
            var hasher = Insecure.MD5()
            hasher.update(data: Data(round & 1 == 1 ? password : intermediate))
            if round % 3 != 0 { hasher.update(data: Data(salt)) }
            if round % 7 != 0 { hasher.update(data: Data(password)) }
            hasher.update(data: Data(round & 1 == 1 ? intermediate : password))
            intermediate = Array(hasher.finalize())
        }

        var output = "$1$" + String(decoding: salt, as: UTF8.self) + "$"
        for (a, b, c) in [(0, 6, 12), (1, 7, 13), (2, 8, 14), (3, 9, 15), (4, 10, 5)] {
            append24Bits(intermediate[a], intermediate[b], intermediate[c], characters: 4, to: &output)
        }
        append24Bits(0, 0, intermediate[11], characters: 2, to: &output)
        return output
    }

    // MARK: - sha256-crypt ($5$) / sha512-crypt ($6$), implicit 5000 rounds

    private static func shaCrypt<H: HashFunction>(
        _: H.Type, prefix: String, password: [UInt8], salt: [UInt8]
    ) -> String {
        let digestSize = H.Digest.byteCount

        func digest(_ chunks: [[UInt8]]) -> [UInt8] {
            var hasher = H()
            for chunk in chunks { hasher.update(data: Data(chunk)) }
            return Array(hasher.finalize())
        }

        func repeated(_ block: [UInt8], to length: Int) -> [UInt8] {
            guard length > 0 else { return [] }
            var output = [UInt8]()
            output.reserveCapacity(length)
            while output.count + block.count <= length { output += block }
            output += block[0..<(length - output.count)]
            return output
        }

        var alternate = digest([password, salt, password])

        var context = H()
        context.update(data: Data(password))
        context.update(data: Data(salt))
        context.update(data: Data(repeated(alternate, to: password.count)))
        var bits = password.count
        while bits > 0 {
            context.update(data: Data(bits & 1 == 1 ? alternate : password))
            bits >>= 1
        }
        alternate = Array(context.finalize())

        var passwordContext = H()
        for _ in 0..<password.count { passwordContext.update(data: Data(password)) }
        let pBytes = repeated(Array(passwordContext.finalize()), to: password.count)

        var saltContext = H()
        for _ in 0..<(16 + Int(alternate[0])) { saltContext.update(data: Data(salt)) }
        let sBytes = repeated(Array(saltContext.finalize()), to: salt.count)

        for round in 0..<5000 {
            var hasher = H()
            hasher.update(data: Data(round & 1 == 1 ? pBytes : alternate))
            if round % 3 != 0 { hasher.update(data: Data(sBytes)) }
            if round % 7 != 0 { hasher.update(data: Data(pBytes)) }
            hasher.update(data: Data(round & 1 == 1 ? alternate : pBytes))
            alternate = Array(hasher.finalize())
        }

        var output = prefix + String(decoding: salt, as: UTF8.self) + "$"
        if digestSize == 32 {
            for (a, b, c) in [(0, 10, 20), (21, 1, 11), (12, 22, 2), (3, 13, 23), (24, 4, 14),
                              (15, 25, 5), (6, 16, 26), (27, 7, 17), (18, 28, 8), (9, 19, 29)] {
                append24Bits(alternate[a], alternate[b], alternate[c], characters: 4, to: &output)
            }
            append24Bits(0, alternate[31], alternate[30], characters: 3, to: &output)
        } else {
            for (a, b, c) in [(0, 21, 42), (22, 43, 1), (44, 2, 23), (3, 24, 45), (25, 46, 4),
                              (47, 5, 26), (6, 27, 48), (28, 49, 7), (50, 8, 29), (9, 30, 51),
                              (31, 52, 10), (53, 11, 32), (12, 33, 54), (34, 55, 13), (56, 14, 35),
                              (15, 36, 57), (37, 58, 16), (59, 17, 38), (18, 39, 60), (40, 61, 19),
                              (62, 20, 41)] {
                append24Bits(alternate[a], alternate[b], alternate[c], characters: 4, to: &output)
            }
            append24Bits(0, 0, alternate[63], characters: 2, to: &output)
        }
        return output
    }

    // MARK: - crypt(3) base64 (least-significant 6 bits first, "./0-9A-Za-z")

    private static let itoa64 = Array("./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")

    private static func append24Bits(_ b2: UInt8, _ b1: UInt8, _ b0: UInt8, characters: Int, to output: inout String) {
        var word = (UInt32(b2) << 16) | (UInt32(b1) << 8) | UInt32(b0)
        for _ in 0..<characters {
            output.append(itoa64[Int(word & 0x3F)])
            word >>= 6
        }
    }
}
