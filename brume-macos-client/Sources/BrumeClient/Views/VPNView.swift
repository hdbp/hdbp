import SwiftUI
import GLiNetKit

struct VPNView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section("WireGuard client") {
                Toggle("Enabled", isOn: wireGuardBinding)
                    .toggleStyle(.switch)
                if let error = model.lastActionError {
                    Text(error).foregroundStyle(.red)
                }
            }
            Section {
                DisclosureGroup("Raw WireGuard status") {
                    ScrollView {
                        Text(model.wireGuardStatus.prettyPrinted())
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 260)
                }
            } footer: {
                Text("VPN profiles are managed in the router's own admin panel; this app starts and stops the configured tunnel.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("VPN")
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await model.refresh() }
                }
            }
        }
    }

    private var wireGuardBinding: Binding<Bool> {
        Binding(
            get: { model.wireGuardRunning },
            set: { newValue in
                Task { await model.setWireGuardClient(running: newValue) }
            }
        )
    }
}
