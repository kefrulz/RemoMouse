import SwiftUI

@main
struct RemoMouseApp: App {
    @State private var model = RemoMouseModel()

    var body: some Scene {
        MenuBarExtra("RemoMouse", systemImage: model.isEnabled ? "appletvremote.gen1.fill" : "pause.circle.fill") {
            RemoMousePopoverView(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            RemoMouseSettingsView(model: model)
        }
    }
}
