import Foundation
import Observation
import GLiNetKit

/// Application state: one router connection, refreshed on a timer while the
/// app runs. UI-facing; all members are MainActor-isolated.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case disconnected
        case connecting
        case connected
        /// TLS handshake found a certificate that is neither system-trusted
        /// nor pinned; the user must approve its fingerprint (TOFU).
        case untrustedCertificate(fingerprint: String)
        case failed(String)
    }

    private(set) var phase: Phase = .disconnected
    private(set) var status: SystemStatus?
    private(set) var clients: [ConnectedClient] = []
    private(set) var wireGuardStatus: JSONValue = .null
    private(set) var lastRefresh: Date?
    var lastActionError: String?

    private var client: GLRouterClient?
    private var refreshTask: Task<Void, Never>?

    static let defaultHost = "192.168.8.1"

    var host: String {
        UserDefaults.standard.string(forKey: "routerHost") ?? Self.defaultHost
    }

    var username: String {
        UserDefaults.standard.string(forKey: "routerUsername") ?? "root"
    }

    var isConnected: Bool { phase == .connected }

    var wireGuardRunning: Bool {
        wireGuardStatus.firstValue(forKey: "status")?.boolValue
            ?? wireGuardStatus.firstValue(forKey: "enable")?.boolValue
            ?? false
    }

    // MARK: - Connection lifecycle

    func connect(password explicitPassword: String? = nil) async {
        let host = self.host
        guard let url = URL(string: "https://\(host)") else {
            phase = .failed("“\(host)” is not a valid router address.")
            return
        }
        guard let password = explicitPassword ?? Keychain.password(account: host), !password.isEmpty else {
            phase = .failed("Enter the router's admin password.")
            return
        }

        phase = .connecting
        lastActionError = nil
        let pinned = UserDefaults.standard.string(forKey: "pinnedFingerprint.\(host)")
        let transport = URLSessionTransport(pinnedSHA256Fingerprint: pinned)
        let client = GLRouterClient(baseURL: url, username: username, transport: transport)
        self.client = client

        do {
            try await client.login(password: password)
            Keychain.setPassword(password, account: host)
            phase = .connected
            await refresh()
            startRefreshLoop()
        } catch GLError.untrustedServerCertificate(let fingerprint) {
            phase = .untrustedCertificate(fingerprint: fingerprint)
        } catch GLError.rpc(let code, let message) {
            phase = .failed("Login rejected (\(code)): \(message)")
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Pin the fingerprint presented during the failed handshake, then retry.
    func trustCurrentCertificate() async {
        guard case .untrustedCertificate(let fingerprint) = phase else { return }
        UserDefaults.standard.set(fingerprint, forKey: "pinnedFingerprint.\(host)")
        await connect()
    }

    func disconnect() async {
        if let client { await client.logout() }
        resetState()
    }

    private func resetState() {
        refreshTask?.cancel()
        refreshTask = nil
        client = nil
        phase = .disconnected
        status = nil
        clients = []
        wireGuardStatus = .null
    }

    // MARK: - Data refresh

    func refresh() async {
        guard let client, isConnected else { return }
        do {
            status = try await client.systemStatus()
        } catch {
            phase = .failed(error.localizedDescription)
            return
        }
        // Secondary panels degrade gracefully if a module is unavailable on
        // this firmware; the dashboard stays alive on system status alone.
        clients = (try? await client.connectedClients()) ?? clients
        wireGuardStatus = (try? await client.wireGuardClientStatus()) ?? wireGuardStatus
        lastRefresh = Date()
    }

    private func startRefreshLoop() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                await self?.refresh()
            }
        }
    }

    // MARK: - Actions

    func setWireGuardClient(running: Bool) async {
        guard let client else { return }
        do {
            if running {
                try await client.startWireGuardClient()
            } else {
                try await client.stopWireGuardClient()
            }
            wireGuardStatus = (try? await client.wireGuardClientStatus()) ?? wireGuardStatus
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    func reboot() async {
        guard let client else { return }
        do {
            try await client.reboot()
            // The router is going down; skip the network logout.
            resetState()
        } catch {
            lastActionError = error.localizedDescription
        }
    }
}
