import SwiftUI
import GLiNetKit

struct MainWindow: View {
    @Environment(AppModel.self) private var model
    @State private var selection: SidebarItem? = .dashboard

    enum SidebarItem: String, CaseIterable, Identifiable {
        case dashboard = "Dashboard"
        case clients = "Clients"
        case vpn = "VPN"

        var id: Self { self }

        var systemImage: String {
            switch self {
            case .dashboard: return "gauge.with.dots.needle.50percent"
            case .clients: return "desktopcomputer.and.macbook"
            case .vpn: return "lock.shield"
            }
        }
    }

    var body: some View {
        Group {
            if model.isConnected {
                NavigationSplitView {
                    List(SidebarItem.allCases, selection: $selection) { item in
                        Label(item.rawValue, systemImage: item.systemImage)
                    }
                    .navigationSplitViewColumnWidth(min: 160, ideal: 180)
                } detail: {
                    switch selection ?? .dashboard {
                    case .dashboard: DashboardView()
                    case .clients: ClientsView()
                    case .vpn: VPNView()
                    }
                }
            } else {
                ConnectView()
            }
        }
        .frame(minWidth: 680, minHeight: 440)
    }
}

/// Shown until a session is established: connection form, progress,
/// certificate trust prompt, and error states.
struct ConnectView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("routerHost") private var host = AppModel.defaultHost
    @AppStorage("routerUsername") private var username = "root"
    @State private var password = ""

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
            Text("Connect to your Brume 3")
                .font(.title2.weight(.semibold))

            Form {
                TextField("Router address", text: $host, prompt: Text(AppModel.defaultHost))
                TextField("Username", text: $username)
                SecureField("Admin password", text: $password)
            }
            .formStyle(.columns)
            .frame(maxWidth: 320)
            .disabled(model.phase == .connecting)

            switch model.phase {
            case .connecting:
                ProgressView()
            case .untrustedCertificate(let fingerprint):
                VStack(spacing: 8) {
                    Text("This router presented a self-signed certificate.")
                    Text(fingerprint)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .foregroundStyle(.secondary)
                    Text("Compare it with the fingerprint shown in the router's admin panel before trusting.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Trust This Router") {
                        Task { await model.trustCurrentCertificate() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: 380)
                .multilineTextAlignment(.center)
            case .failed(let message):
                Text(message)
                    .foregroundStyle(.red)
                    .frame(maxWidth: 380)
                    .multilineTextAlignment(.center)
            default:
                EmptyView()
            }

            if model.phase != .connecting {
                Button("Connect") {
                    Task { await model.connect(password: password.isEmpty ? nil : password) }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(32)
        .task {
            password = Keychain.password(account: host) ?? ""
        }
    }
}
