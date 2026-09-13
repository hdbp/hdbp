import SwiftUI
import GLiNetKit

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section("Router") {
                LabeledContent("Model", value: model.status?.model ?? "—")
                LabeledContent("Firmware", value: model.status?.firmwareVersion ?? "—")
                LabeledContent("Uptime", value: model.status?.uptimeDescription ?? "—")
                LabeledContent("LAN IP", value: model.status?.lanIP ?? model.host)
            }
            Section("Load") {
                LabeledContent("Load average", value: loadAverageText)
                LabeledContent("Memory", value: memoryText)
                LabeledContent("Clients online", value: "\(model.clients.filter(\.online).count)")
            }
            Section {
                DisclosureGroup("Raw system status") {
                    ScrollView {
                        Text(model.status?.raw.prettyPrinted() ?? "{}")
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 260)
                }
            }
            if let error = model.lastActionError {
                Text(error).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Dashboard")
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await model.refresh() }
                }
            }
            ToolbarItem {
                RebootButton()
            }
        }
    }

    private var loadAverageText: String {
        let load = model.status?.loadAverage ?? []
        guard !load.isEmpty else { return "—" }
        return load.map { String(format: "%.2f", $0) }.joined(separator: "  ")
    }

    private var memoryText: String {
        guard let total = model.status?.memoryTotalBytes, total > 0 else { return "—" }
        let free = model.status?.memoryFreeBytes ?? 0
        let used = total - free
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        return "\(formatter.string(fromByteCount: Int64(used))) of \(formatter.string(fromByteCount: Int64(total)))"
    }
}

struct RebootButton: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false

    var body: some View {
        Button("Reboot", systemImage: "power") {
            confirming = true
        }
        .confirmationDialog("Reboot the router?", isPresented: $confirming) {
            Button("Reboot", role: .destructive) {
                Task { await model.reboot() }
            }
        } message: {
            Text("All clients will lose connectivity for about a minute.")
        }
    }
}
