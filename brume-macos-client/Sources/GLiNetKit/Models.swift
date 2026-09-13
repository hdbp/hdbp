import Foundation

/// Wrapper over `system.get_status` output. The exact shape differs between
/// firmware builds, so fields are extracted leniently and `raw` stays
/// available for anything not modelled.
public struct SystemStatus: Sendable, Equatable {
    public let raw: JSONValue

    public init(json: JSONValue) {
        self.raw = json
    }

    public var model: String? {
        raw.firstValue(forKey: "model")?.stringValue
    }

    public var firmwareVersion: String? {
        raw.firstValue(forKey: "firmware_version")?.stringValue
            ?? raw.firstValue(forKey: "version")?.stringValue
    }

    public var uptimeSeconds: Int? {
        raw.firstValue(forKey: "uptime")?.intValue
    }

    public var lanIP: String? {
        raw.firstValue(forKey: "lan_ip")?.stringValue
    }

    public var loadAverage: [Double] {
        raw.firstValue(forKey: "load_average")?.arrayValue?.compactMap(\.doubleValue) ?? []
    }

    public var memoryTotalBytes: Int? {
        raw.firstValue(forKey: "memory_total")?.intValue
            ?? raw.firstValue(forKey: "total")?.intValue
    }

    public var memoryFreeBytes: Int? {
        raw.firstValue(forKey: "memory_free")?.intValue
            ?? raw.firstValue(forKey: "free")?.intValue
    }

    public var uptimeDescription: String? {
        guard let seconds = uptimeSeconds else { return nil }
        let days = seconds / 86400
        let hours = (seconds % 86400) / 3600
        let minutes = (seconds % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h \(minutes)m" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}

/// One entry from `clients.get_list`.
public struct ConnectedClient: Identifiable, Sendable, Equatable {
    public let raw: JSONValue

    public init(json: JSONValue) {
        self.raw = json
    }

    public var id: String { mac ?? ip ?? name ?? "unknown" }

    public var name: String? {
        raw["name"].stringValue ?? raw["hostname"].stringValue ?? raw["alias"].stringValue
    }

    public var ip: String? {
        raw["ip"].stringValue
    }

    public var mac: String? {
        raw["mac"].stringValue
    }

    public var online: Bool {
        raw["online"].boolValue ?? true
    }

    public var interfaceType: String? {
        raw["iface"].stringValue ?? raw["type"].stringValue
    }

    public var displayName: String {
        if let name, !name.isEmpty, name != "*" { return name }
        return ip ?? mac ?? "Unknown device"
    }
}
