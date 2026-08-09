import SwiftUI

@main
struct RemoMouseProbeApp: App {
    var body: some Scene {
        WindowGroup("RemoMouse Hardware Probe") {
            ProbeView()
        }
        .defaultSize(width: 740, height: 760)
        .windowResizability(.contentMinSize)
    }
}
