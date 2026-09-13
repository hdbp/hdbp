import SwiftUI
import AppKit
import GLiNetKit

/// Compact status panel shown from the menu bar icon — the surface the app
/// is designed around: glance at the gateway, flip the VPN, get out.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle()
                    .fill(model.isConnected ? .green : .orange)
                    .frame(width: 9, height: 9)
                Text(model.isConnected ? (model.status?.model ?? "Brume 3") : "Not connected")
                    .font(.headline)
                Spacer()
                Text(model.host)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if model.isConnected {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    GridRow {
                        Text("Uptime").foregroundStyle(.secondary)
                        Text(model.status?.uptimeDescription ?? "—")
                    }
                    GridRow {
                        Text("Clients").foregroundStyle(.secondary)
                        Text("\(model.clients.filter(\.online).count) online")
                    }
                }
                .font(.callout)

                Toggle("WireGuard VPN", isOn: Binding(
                    get: { model.wireGuardRunning },
                    set: { newValue in Task { await model.setWireGuardClient(running: newValue) } }
                ))
                .toggleStyle(.switch)

                if let error = model.lastActionError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Divider()

            HStack {
                Button(model.isConnected ? "Open Brume Client" : "Connect…") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                if model.isConnected {
                    Button("Refresh") {
                        Task { await model.refresh() }
                    }
                }
            }
            .buttonStyle(.link)

            HStack {
                SettingsLink {
                    Text("Settings…")
                }
                Spacer()
                Button("Quit") {
                    NSApp.terminate(nil)
                }
            }
            .buttonStyle(.link)
        }
        .padding(14)
        .frame(width: 280)
    }
}
