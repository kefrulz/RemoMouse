import AppKit
import Observation
import RemoMouseHardware

@MainActor
@Observable
final class RemoMouseModel {
    enum ConnectionState: String {
        case looking = "Looking for Siri Remote"
        case connected = "Siri Remote connected"
        case sleeping = "Remote sleeping"
    }

    private(set) var connection = ConnectionState.looking
    var isEnabled = true
    var speed = 7.0 { didSet { pointer.speed = speed } }
    private(set) var lastInput = "Waiting for input"

    private let pointer = PointerController()
    private var monitor: SiriRemoteHIDMonitor?

    var hasAccessibility: Bool { pointer.isTrusted }

    init() {
        monitor = SiriRemoteHIDMonitor { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        monitor?.start()
        if !pointer.isTrusted {
            pointer.requestAccessibility()
        }
    }

    func toggle() {
        isEnabled.toggle()
        if !isEnabled { pointer.releaseAll() }
    }

    func requestAccessibility() { pointer.requestAccessibility() }

    func quit() {
        pointer.releaseAll()
        monitor?.stop()
        NSApplication.shared.terminate(nil)
    }

    private func handle(_ event: SiriRemoteHIDEvent) {
        switch event {
        case .connected:
            connection = .connected
        case .disconnected:
            connection = .sleeping
            pointer.releaseAll()
        case let .frame(frame):
            connection = .connected
            lastInput = "Remote input received"
            if isEnabled { pointer.handle(frame) }
        case let .element(value):
            connection = .connected
            lastInput = "Touch input received"
            if isEnabled { pointer.handle(value) }
        }
    }
}
