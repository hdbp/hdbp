import Foundation

/// Typed convenience wrappers over the modules the app uses. Module and
/// method names follow the GL.iNet 4.x SDK API (dev.gl-inet.com); anything
/// not wrapped here is reachable through `call(_:_:_:)` directly, and
/// unrecognised names surface as `GLError.rpc` — confirm against the API
/// docs for the firmware actually installed on the device.
public extension GLRouterClient {
    // MARK: System

    func systemStatus() async throws -> SystemStatus {
        SystemStatus(json: try await call("system", "get_status"))
    }

    func systemInfo() async throws -> JSONValue {
        try await call("system", "get_info")
    }

    func reboot() async throws {
        try await call("system", "reboot")
    }

    // MARK: Connected clients

    func connectedClients() async throws -> [ConnectedClient] {
        let result = try await call("clients", "get_list")
        let list = result["clients"].arrayValue ?? result.arrayValue ?? []
        return list.map(ConnectedClient.init(json:))
    }

    // MARK: WireGuard client (the Brume's headline feature)

    func wireGuardClientStatus() async throws -> JSONValue {
        try await call("wg-client", "get_status")
    }

    func startWireGuardClient() async throws {
        try await call("wg-client", "start")
    }

    func stopWireGuardClient() async throws {
        try await call("wg-client", "stop")
    }

    // MARK: WireGuard server

    func wireGuardServerStatus() async throws -> JSONValue {
        try await call("wg-server", "get_status")
    }

    // MARK: AdGuard Home

    func adGuardHomeStatus() async throws -> JSONValue {
        try await call("adguardhome", "get_status")
    }
}
