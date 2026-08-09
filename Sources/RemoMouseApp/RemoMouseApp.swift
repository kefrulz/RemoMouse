import SwiftUI

private final class RemoMouseAppDelegate: NSObject, NSApplicationDelegate {
    private var previewWindow: NSWindow?
    private var previewModel: RemoMouseModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--preview-popover") || arguments.contains("--preview-settings") else { return }

        let model = RemoMouseModel()
        previewModel = model
        let showsPopover = arguments.contains("--preview-popover")
        let content = showsPopover
            ? AnyView(RemoMousePopoverView(model: model))
            : AnyView(RemoMouseSettingsView(model: model))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: showsPopover ? NSSize(width: 390, height: 650) : NSSize(width: 940, height: 680)),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = showsPopover ? "RemoMouse Popover Preview" : "RemoMouse Settings Preview"
        window.contentView = NSHostingView(rootView: content)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        previewWindow = window
    }
}

@main
struct RemoMouseApp: App {
    @NSApplicationDelegateAdaptor(RemoMouseAppDelegate.self) private var appDelegate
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
