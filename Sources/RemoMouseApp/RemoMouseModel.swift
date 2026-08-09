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
    private(set) var isCapturingMotion = false
    private(set) var motionCaptureElapsed = 0
    private(set) var motionCaptureReportCount = 0
    private(set) var motionCaptureStatus = ""

    private let pointer = PointerController()
    private var monitor: SiriRemoteHIDMonitor?
    private var multitouchMonitor: SiriRemoteMultitouchMonitor?
    private var isTouchStarted = false
    private var buttonInterpreter = SiriRemoteButtonInterpreter()
    private var motionMonitor: SiriRemoteMotionMonitor?
    private var motionEventTask: Task<Void, Never>?
    private var motionTimerTask: Task<Void, Never>?
    private var motionReports: [SiriRemoteRawMotionReport] = []
    private var motionBudget = SiriRemoteMotionCaptureBudget()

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
        if ProcessInfo.processInfo.arguments.contains("--capture-motion") {
            Task { @MainActor [weak self] in
                self?.startMotionCapture()
            }
        }
    }

    func toggle() {
        isEnabled.toggle()
        if !isEnabled { pointer.releaseAll() }
    }

    func requestAccessibility() { pointer.requestAccessibility() }

    func quit() {
        cancelMotionCapture()
        pointer.releaseAll()
        monitor?.stop()
        NSApplication.shared.terminate(nil)
    }

    var motionCaptureInstruction: String {
        switch motionCaptureElapsed {
        case 0...2: "Hold the remote still"
        case 3...6: "Turn right, then left"
        case 7...10: "Tilt up, then down"
        case 11...14: "Roll clockwise, then back"
        default: "Hold the remote still"
        }
    }

    func startMotionCapture() {
        guard !isCapturingMotion else { return }
        isCapturingMotion = true
        motionCaptureElapsed = 0
        motionCaptureReportCount = 0
        motionCaptureStatus = "Wake the remote, then follow the motion guide"
        motionReports.removeAll(keepingCapacity: true)
        motionBudget = SiriRemoteMotionCaptureBudget()

        let monitor = SiriRemoteMotionMonitor()
        motionMonitor = monitor
        motionEventTask = Task { [weak self] in
            for await event in monitor.events() {
                guard !Task.isCancelled else { break }
                self?.handle(event)
            }
        }
        motionTimerTask = Task { [weak self] in
            for second in 1...20 {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
                guard let self, self.isCapturingMotion else { return }
                self.motionCaptureElapsed = second
            }
            self?.finishMotionCapture()
        }
    }

    func cancelMotionCapture() {
        guard isCapturingMotion else { return }
        motionCaptureStatus = "Capture cancelled"
        stopMotionMonitor()
    }

    private func handle(_ event: SiriRemoteHIDEvent) {
        switch event {
        case .connected:
            connection = .connected
            startTouchIfNeeded()
        case .disconnected:
            connection = .sleeping
            isTouchStarted = false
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

    private func handle(_ event: SiriRemoteMotionEvent) {
        guard isCapturingMotion else { return }
        switch event {
        case .connected:
            motionCaptureStatus = "Sensor connected"
        case .disconnected:
            motionCaptureStatus = "Remote sleeping — press a button to wake it"
        case let .report(report):
            switch motionBudget.record(byteCount: report.bytes.count) {
            case .accepted:
                motionReports.append(report)
                motionCaptureReportCount = motionReports.count
            case .limitReached:
                motionCaptureStatus = "Capture limit reached"
                finishMotionCapture()
            case .ignored:
                break
            }
        case let .warning(message):
            motionCaptureStatus = message
        }
    }

    private func finishMotionCapture() {
        guard isCapturingMotion else { return }
        do {
            let data = try SiriRemoteMotionCaptureEncoder.encode(motionReports)
            let fileManager = FileManager.default
            let support = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let directory = support
                .appending(path: "RemoMouse", directoryHint: .isDirectory)
                .appending(path: "Motion Captures", directoryHint: .isDirectory)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let formatter = ISO8601DateFormatter()
            let filename = "motion-\(formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-" )).jsonl"
            try data.write(to: directory.appending(path: filename), options: .atomic)
            motionCaptureStatus = "Saved \(motionReports.count) reports locally"
        } catch {
            motionCaptureStatus = "Could not save capture: \(error.localizedDescription)"
        }
        stopMotionMonitor(keepStatus: true)
    }

    private func stopMotionMonitor(keepStatus: Bool = false) {
        motionMonitor?.stop()
        motionMonitor = nil
        motionEventTask?.cancel()
        motionEventTask = nil
        motionTimerTask?.cancel()
        motionTimerTask = nil
        motionReports.removeAll(keepingCapacity: false)
        isCapturingMotion = false
        if !keepStatus && motionCaptureStatus.isEmpty {
            motionCaptureStatus = "Capture stopped"
        }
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
