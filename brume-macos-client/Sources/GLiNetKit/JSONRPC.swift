import Foundation

/// Loosely-typed JSON tree. The GL.iNet API's response shapes vary between
/// firmware releases (numbers arrive as strings, fields appear and disappear),
/// so everything is decoded into this and read back through lenient accessors.
public enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
}

extension JSONValue: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let value):
            try container.encode(value)
        case .number(let value):
            // Encode integral values without a trailing ".0"; some firmware
            // endpoints reject floats where they expect ints.
            if value == value.rounded(), value.magnitude < 1e15 {
                try container.encode(Int64(value))
            } else {
                try container.encode(value)
            }
        case .string(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }
}

public extension JSONValue {
    var stringValue: String? {
        switch self {
        case .string(let value): return value
        case .number(let value): return value == value.rounded() ? String(Int64(value)) : String(value)
        default: return nil
        }
    }

    var intValue: Int? {
        switch self {
        case .number(let value): return Int(value)
        case .string(let value): return Int(value)
        case .bool(let value): return value ? 1 : 0
        default: return nil
        }
    }

    var doubleValue: Double? {
        switch self {
        case .number(let value): return value
        case .string(let value): return Double(value)
        default: return nil
        }
    }

    var boolValue: Bool? {
        switch self {
        case .bool(let value): return value
        case .number(let value): return value != 0
        case .string(let value):
            switch value.lowercased() {
            case "1", "true", "yes", "on": return true
            case "0", "false", "no", "off": return false
            default: return nil
            }
        default: return nil
        }
    }

    var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    var isNull: Bool { self == .null }

    subscript(key: String) -> JSONValue {
        objectValue?[key] ?? .null
    }

    subscript(index: Int) -> JSONValue {
        if case .array(let value) = self, value.indices.contains(index) { return value[index] }
        return .null
    }

    /// Depth-first search for the first value stored under `key` anywhere in
    /// the tree. Firmware releases move fields between nesting levels; this
    /// keeps display code working across them.
    func firstValue(forKey key: String) -> JSONValue? {
        switch self {
        case .object(let object):
            if let value = object[key] { return value }
            for value in object.values {
                if let found = value.firstValue(forKey: key) { return found }
            }
        case .array(let array):
            for value in array {
                if let found = value.firstValue(forKey: key) { return found }
            }
        default:
            break
        }
        return nil
    }

    func prettyPrinted() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self) else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension JSONValue: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
                     ExpressibleByFloatLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral,
                     ExpressibleByDictionaryLiteral {
    public init(nilLiteral: ()) { self = .null }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(stringLiteral value: String) { self = .string(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}

// MARK: - JSON-RPC 2.0 envelopes

struct RPCRequest: Encodable {
    let jsonrpc = "2.0"
    let id: Int
    let method: String
    let params: JSONValue
}

struct RPCResponse: Decodable {
    let result: JSONValue?
    let error: RPCErrorPayload?
}

struct RPCErrorPayload: Decodable {
    let code: Int
    let message: String?
}

// MARK: - Errors

public enum GLError: Error, Equatable, Sendable {
    /// The response was not valid JSON-RPC or lacked an expected field.
    case invalidResponse
    /// The router returned a JSON-RPC error other than "access denied".
    case rpc(code: Int, message: String)
    /// Error -32000: the sid is missing, invalid, or expired.
    case sessionExpired
    /// `call` was used before `login`.
    case notLoggedIn
    /// TLS handshake failed and the presented certificate is not the pinned
    /// one. Carries the SHA-256 fingerprint of the leaf certificate so UI can
    /// offer trust-on-first-use.
    case untrustedServerCertificate(fingerprintSHA256: String)
    /// Non-2xx HTTP status from the /rpc endpoint.
    case httpStatus(Int)
}

extension GLError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The router sent an unexpected response."
        case .rpc(let code, let message):
            return "Router error \(code): \(message)"
        case .sessionExpired:
            return "The session has expired."
        case .notLoggedIn:
            return "Not logged in."
        case .untrustedServerCertificate(let fingerprint):
            return "The router's TLS certificate is not trusted (SHA-256 \(fingerprint))."
        case .httpStatus(let status):
            return "The router responded with HTTP \(status)."
        }
    }
}
