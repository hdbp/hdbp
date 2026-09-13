import SwiftUI

@main
struct BrumeClientApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Brume Client", id: "main") {
            MainWindow()
                .environment(model)
        }

        MenuBarExtra("Brume", systemImage: "shield.lefthalf.filled") {
            MenuBarView()
                .environment(model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}
