import AppKit
import Observation
import RemoMouseDomain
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
    private(set) var ergonomicProfile = SiriRemoteErgonomicProfile.balanced
    var speed = 7.0 {
        didSet {
            guard speed != ergonomicProfile.pointerSpeed else { return }
            ergonomicProfile.pointerSpeed = speed
            ergonomicProfile = ergonomicProfile.validated()
            pointer.apply(profile: ergonomicProfile)
        }
    }
    private(set) var lastInput = "Waiting for input"
    private(set) var isCapturingMotion = false
    private(set) var motionCaptureElapsed = 0
    private(set) var motionCaptureReportCount = 0
    private(set) var motionCaptureStatus = ""
    private(set) var hasAirPointer = false
    private(set) var touchPreviewSample: SiriRemoteMultitouchSample?
    private(set) var isCalibrating = false

    private let pointer = PointerController()
    private let settingsStore: RemoMouseSettingsStore
    private var monitor: SiriRemoteHIDMonitor?
    private var multitouchMonitor: SiriRemoteMultitouchMonitor?
    private var isTouchStarted = false
    private var lastTouchFrameAt = ProcessInfo.processInfo.systemUptime
    private var lastTouchRestartAt = 0.0
    private var lastRemoteInteractionAt = 0.0
    private var touchRecoveryTask: Task<Void, Never>?
    private var buttonInterpreter = SiriRemoteButtonInterpreter()
    private let gameController = GameControllerTransport()
    private var gameControllerTask: Task<Void, Never>?
    private var motionMonitor: SiriRemoteMotionMonitor?
    private var motionEventTask: Task<Void, Never>?
    private var motionTimerTask: Task<Void, Never>?
    private var motionReports: [SiriRemoteRawMotionReport] = []
    private var motionBudget = SiriRemoteMotionCaptureBudget()
    private var keyboardOverlay: KeyboardOverlayController!
    private var focusedTextObserver: FocusedTextObserver!
    var automaticKeyboard = true {
        didSet { if !automaticKeyboard { keyboardOverlay?.hide() } }
    }
    private(set) var isKeyboardVisible = false

    var hasAccessibility: Bool { pointer.isTrusted }

    init() {
        settingsStore = RemoMouseSettingsStore()
        ergonomicProfile = settingsStore.profile
        speed = ergonomicProfile.pointerSpeed
        pointer.apply(profile: ergonomicProfile)
        monitor = SiriRemoteHIDMonitor { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        monitor?.start()
        gameControllerTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await event in await gameController.events() {
                    guard !Task.isCancelled else { return }
                    self.handle(event)
                }
            } catch {
                self.hasAirPointer = false
                if self.mode == .airPointer { self.mode = .pointer }
            }
        }
        multitouchMonitor = SiriRemoteMultitouchMonitor { [weak self] sample in
            Task { @MainActor in self?.handle(sample) }
        }
        startTouchIfNeeded()
        keyboardOverlay = KeyboardOverlayController()
        keyboardOverlay.onVisibilityChanged = { [weak self] visible in
            self?.isKeyboardVisible = visible
        }
        focusedTextObserver = FocusedTextObserver { [weak self] context in
            guard let self else { return }
            let wasRemoteDriven = ProcessInfo.processInfo.systemUptime
                - self.lastRemoteInteractionAt <= 1.2
            if self.automaticKeyboard, wasRemoteDriven, let context {
                self.keyboardOverlay.show(context: context)
            } else if context == nil {
                self.keyboardOverlay.hide()
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--show-keyboard") {
            Task { @MainActor [weak self] in self?.showKeyboard() }
        }
        if ProcessInfo.processInfo.arguments.contains("--capture-motion") {
            Task { @MainActor [weak self] in
                self?.startMotionCapture()
            }
        }
    }

    func toggle() {
        isEnabled.toggle()
        if !isEnabled {
            pointer.releaseAll()
            keyboardOverlay?.hide()
        }
    }

    func selectMode(_ newMode: RemoMouseInputMode) {
        guard newMode != .airPointer || hasAirPointer else { return }
        guard mode != newMode else { return }
        pointer.releaseAll()
        mode = newMode
        lastInput = switch newMode {
        case .pointer: "Trackpad mode"
        case .scroll: "Scroll mode"
        case .airPointer: "Air Pointer mode"
        }
    }

    func requestAccessibility() { pointer.requestAccessibility() }

    func applyErgonomicProfile(_ profile: SiriRemoteErgonomicProfile) {
        ergonomicProfile = profile.validated()
        speed = ergonomicProfile.pointerSpeed
        pointer.apply(profile: ergonomicProfile)
        _ = settingsStore.save(ergonomicProfile)
    }

    func resetErgonomicProfile() {
        applyErgonomicProfile(.balanced)
    }

    func beginCalibration() {
        pointer.releaseAll()
        isCalibrating = true
    }

    func endCalibration(applying profile: SiriRemoteErgonomicProfile? = nil) {
        isCalibrating = false
        if let profile { applyErgonomicProfile(profile) }
    }

    func quit() {
        cancelMotionCapture()
        gameControllerTask?.cancel()
        Task { await gameController.stop() }
        pointer.releaseAll()
        monitor?.stop()
        focusedTextObserver?.stop()
        keyboardOverlay?.hide()
        NSApplication.shared.terminate(nil)
    }

    func showKeyboard() { keyboardOverlay.showManually() }
    func hideKeyboard() { keyboardOverlay.hide() }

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
        lastRemoteInteractionAt = ProcessInfo.processInfo.systemUptime
        switch event {
        case .connected:
            connection = .connected
            startTouchIfNeeded()
        case .disconnected:
            connection = .sleeping
            isTouchStarted = false
            touchRecoveryTask?.cancel()
            touchRecoveryTask = nil
            pointer.releaseAll()
        case let .frame(frame):
            connection = .connected
            refreshTouchAfterIdleIfNeeded()
            lastInput = "Remote input received"
            handleCommands(buttonInterpreter.commands(for: frame.buttonMask))
            if isEnabled { pointer.handle(frame) }
        case let .element(value):
            connection = .connected
            refreshTouchAfterIdleIfNeeded()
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
        lastRemoteInteractionAt = ProcessInfo.processInfo.systemUptime
        lastTouchFrameAt = ProcessInfo.processInfo.systemUptime
        isTouchStarted = true
        touchRecoveryTask?.cancel()
        touchRecoveryTask = nil
        connection = .connected
        touchPreviewSample = sample.isContact ? sample : nil
        lastInput = sample.touchCount > 1 ? "Two-finger touch" : "Touch surface active"
        if isEnabled, !isCalibrating { pointer.handle(sample, mode: mode) }
    }

    private func handle(_ event: RemoteEvent) {
        switch event {
        case let .motion(sample):
            hasAirPointer = true
            if isEnabled, mode == .airPointer {
                pointer.handle(sample)
                lastInput = "Air Pointer active"
            }
        case .disconnected:
            hasAirPointer = false
            if mode == .airPointer {
                mode = .pointer
                pointer.releaseAll()
                lastInput = "Motion disconnected — Trackpad mode"
            }
        default:
            break
        }
    }

    private func refreshTouchAfterIdleIfNeeded() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastTouchFrameAt >= 2, now - lastTouchRestartAt >= 1 else {
            startTouchIfNeeded()
            return
        }
        guard touchRecoveryTask == nil else { return }
        lastTouchRestartAt = now
        let staleFrameTime = lastTouchFrameAt
        pointer.releaseAll()
        lastInput = "Reconnecting touch…"
        touchRecoveryTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for delay in [0, 350, 900, 1_500] {
                if delay > 0 {
                    try? await Task.sleep(for: .milliseconds(delay))
                }
                guard !Task.isCancelled, self.lastTouchFrameAt <= staleFrameTime else {
                    self.touchRecoveryTask = nil
                    return
                }
                self.isTouchStarted = await self.multitouchMonitor?.restartAsync() == true
            }
            if self.lastTouchFrameAt <= staleFrameTime {
                self.lastInput = "Touch unavailable — press a remote button"
            }
            self.touchRecoveryTask = nil
        }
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
                if mode == .pointer {
                    mode = hasAirPointer ? .airPointer : .scroll
                } else {
                    mode = .pointer
                }
                pointer.releaseAll()
                lastInput = mode == .airPointer
                    ? "Hold still briefly to calibrate Air Pointer"
                    : "\(mode.rawValue) mode"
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
