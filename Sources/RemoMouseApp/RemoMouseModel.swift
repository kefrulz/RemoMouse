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
    private(set) var mode = RemoMouseInputMode.pointer
    var speed = 7.0 { didSet { pointer.speed = speed } }
    private(set) var lastInput = "Waiting for input"

    private let pointer = PointerController()
    private var monitor: SiriRemoteHIDMonitor?
    private var multitouchMonitor: SiriRemoteMultitouchMonitor?
    private var isTouchStarted = false
    private var buttonInterpreter = SiriRemoteButtonInterpreter()

    var hasAccessibility: Bool { pointer.isTrusted }

    init() {
        monitor = SiriRemoteHIDMonitor { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        monitor?.start()
        multitouchMonitor = SiriRemoteMultitouchMonitor { [weak self] sample in
            Task { @MainActor in self?.handle(sample) }
        }
        startTouchIfNeeded()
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
            startTouchIfNeeded()
        case .disconnected:
            connection = .sleeping
            pointer.releaseAll()
        case let .frame(frame):
            connection = .connected
            startTouchIfNeeded()
            lastInput = "Remote input received"
            handleCommands(buttonInterpreter.commands(for: frame.buttonMask))
            if isEnabled { pointer.handle(frame) }
        case let .element(value):
            connection = .connected
            lastInput = "Touch input received"
            if isEnabled { pointer.handle(value) }
        }
    }

    private func startTouchIfNeeded() {
        guard !isTouchStarted else { return }
        isTouchStarted = multitouchMonitor?.start() == true
        if !isTouchStarted { lastInput = "Wake the remote to enable touch" }
    }

    private func handle(_ sample: SiriRemoteMultitouchSample) {
        connection = .connected
        lastInput = sample.touchCount > 1 ? "Two-finger touch" : "Touch surface active"
        if isEnabled { pointer.handle(sample, mode: mode) }
    }

    private func handleCommands(_ commands: [SiriRemoteCommand]) {
        for command in commands {
            switch command {
            case .toggleMode:
                mode = mode == .pointer ? .scroll : .pointer
                pointer.releaseAll()
                lastInput = "\(mode.rawValue) mode"
            case .toggleEnabled:
                toggle()
                lastInput = isEnabled ? "RemoMouse enabled" : "RemoMouse paused"
            case let .adjustSpeed(delta):
                speed = min(max(speed + delta, 2), 14)
                lastInput = "Pointer speed \(Int(speed))"
            case .missionControl:
                pointer.showMissionControl()
                lastInput = "Mission Control"
            }
        }
    }
}
