import SwiftUI
import GLiNetKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("routerHost") private var host = AppModel.defaultHost
    @AppStorage("routerUsername") private var username = "root"

    var body: some View {
        Form {
            Section("Router") {
                TextField("Address", text: $host, prompt: Text(AppModel.defaultHost))
                TextField("Username", text: $username)
            }
            Section("Security") {
                LabeledContent("Pinned certificate") {
                    Text(pinnedFingerprint ?? "None")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
                Button("Forget pinned certificate") {
                    UserDefaults.standard.removeObject(forKey: "pinnedFingerprint.\(host)")
                }
                .disabled(pinnedFingerprint == nil)
                Button("Forget saved password") {
                    Keychain.deletePassword(account: host)
                }
            }
            Section {
                Button("Disconnect") {
                    Task { await model.disconnect() }
                }
                .disabled(!model.isConnected)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .padding(.vertical, 8)
    }

    private var pinnedFingerprint: String? {
        UserDefaults.standard.string(forKey: "pinnedFingerprint.\(host)")
    }
}
