import SwiftUI
import GLiNetKit

struct ClientsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Table(model.clients) {
            TableColumn("") { client in
                Image(systemName: "circle.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(client.online ? .green : .secondary)
            }
            .width(20)
            TableColumn("Name") { client in
                Text(client.displayName)
            }
            TableColumn("IP address") { client in
                Text(client.ip ?? "—").monospacedDigit()
            }
            TableColumn("MAC") { client in
                Text(client.mac ?? "—").font(.body.monospaced())
            }
            TableColumn("Interface") { client in
                Text(client.interfaceType ?? "—")
            }
        }
        .navigationTitle("Clients")
        .navigationSubtitle("\(model.clients.filter(\.online).count) online")
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await model.refresh() }
                }
            }
        }
    }
}
