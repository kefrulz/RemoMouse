import AppKit
import Foundation
import Observation
import RemoMouseCapture
import RemoMouseDomain
import RemoMouseHardware

@MainActor
@Observable
final class ProbeModel {
    private(set) var state = ProbeState.idle
    private(set) var currentTouch: TouchSample?
    private(set) var currentMotion: MotionSample?
    private(set) var pressedButtons: Set<RemoteButton> = []
    private(set) var observedButtons: Set<RemoteButton> = []
    private(set) var lastEvent = "Ready to begin"
    private(set) var captureURL: URL?
    private(set) var reportURL: URL?

    private let gameController = GameControllerTransport()
    private let hidInventory = CoreHIDInventory()
    private var recorder: EventRecorder?
    private var monitorTasks: [Task<Void, Never>] = []

    var isRunning: Bool {
        state.phase == .discovering || state.phase == .capturing
    }

    func start() {
        guard !isRunning else { return }
        monitorTasks.forEach { $0.cancel() }
        monitorTasks.removeAll()
        state = ProbeStateReducer.reduce(state, state.phase == .failed ? .retry : .started)
        currentTouch = nil
        currentMotion = nil
        pressedButtons = []
        observedButtons = []
        captureURL = nil
        reportURL = nil
        lastEvent = "Looking for the paired Siri Remote…"

        do {
            recorder = try EventRecorder(sensitiveValues: Self.localSensitiveValues)
        } catch {
            fail("Could not create the local capture: \(error.localizedDescription)")
            return
        }

        monitorTasks = [
            Task { [weak self] in await self?.monitorGameController() },
            Task { [weak self] in await self?.monitorCoreHID() },
        ]
    }

    func stop() {
        guard isRunning else { return }
        Task { [weak self] in await self?.finishCapture() }
    }

    func revealCapture() {
        reveal(captureURL)
    }

    func revealReport() {
        reveal(reportURL)
    }

    private func monitorGameController() async {
        let stream = await gameController.events()
        do {
            for try await event in stream {
                guard !Task.isCancelled else { return }
                await handle(event)
            }
        } catch is CancellationError {
            return
        } catch {
            await recordWarning("GameController monitor stopped: \(error.localizedDescription)")
        }
    }

    private func monitorCoreHID() async {
        let stream = await hidInventory.events()
        do {
            for try await event in stream {
                guard !Task.isCancelled else { return }
                await handle(event)
            }
        } catch is CancellationError {
            return
        } catch {
            await recordWarning("CoreHID monitor stopped: \(error.localizedDescription)")
        }
    }

    private func handle(_ event: RemoteEvent) async {
        do {
            try await recorder?.append(.remote(event))
        } catch {
            fail("Capture write failed: \(error.localizedDescription)")
            return
        }

        switch event {
        case .connected:
            state = ProbeStateReducer.reduce(state, .gameControllerConnected)
            lastEvent = "Siri Remote connected through GameController"
        case let .disconnected(reason):
            pressedButtons = []
            lastEvent = reason
        case let .touch(sample):
            currentTouch = sample
            state = ProbeStateReducer.reduce(state, .eventObserved(.touch))
            lastEvent = "Touch \(sample.phase.rawValue)"
        case let .button(_, button, isPressed):
            if isPressed {
                pressedButtons.insert(button)
                observedButtons.insert(button)
            } else {
                pressedButtons.remove(button)
            }
            lastEvent = "\(button.title) \(isPressed ? "pressed" : "released")"
        case let .motion(sample):
            currentMotion = sample
            state = ProbeStateReducer.reduce(state, .eventObserved(.motion))
            lastEvent = "Motion updated"
        case let .battery(_, percentage):
            state = ProbeStateReducer.reduce(state, .eventObserved(.battery))
            lastEvent = "Battery \(percentage)%"
        }
    }

    private func handle(_ event: HIDInventoryEvent) async {
        let now = DispatchTime.now().uptimeNanoseconds
        do {
            switch event {
            case let .matched(summary):
                try await recorder?.append(.device(timestampNanoseconds: now, summary: summary))
                if summary.isRemoteCandidate {
                    state = ProbeStateReducer.reduce(state, .coreHIDConnected)
                    lastEvent = "Apple HID candidate detected"
                }
            case let .report(token, reportID, bytes, timestamp):
                try await recorder?.append(.hidReport(
                    timestampNanoseconds: timestamp,
                    deviceToken: token,
                    reportID: reportID,
                    bytes: bytes
                ))
                lastEvent = "HID report \(reportID) · \(bytes.count) bytes"
            case let .removed(token):
                try await recorder?.append(.note(
                    timestampNanoseconds: now,
                    value: "HID device \(token) removed"
                ))
                lastEvent = "HID candidate disconnected"
            case let .warning(value):
                try await recorder?.append(.warning(timestampNanoseconds: now, value: value))
                lastEvent = value
            }
        } catch {
            fail("Capture write failed: \(error.localizedDescription)")
        }
    }

    private func finishCapture() async {
        lastEvent = "Finishing capture…"
        monitorTasks.forEach { $0.cancel() }
        monitorTasks.removeAll()
        await gameController.stop()
        await hidInventory.stop()

        guard let recorder else {
            fail("The capture recorder is unavailable")
            return
        }

        do {
            if state.observed.isEmpty {
                try await recorder.append(.warning(
                    timestampNanoseconds: DispatchTime.now().uptimeNanoseconds,
                    value: "No public GameController or CoreHID input route was observed"
                ))
            }
            let document = try await recorder.finish()
            let markdown = try ProbeReportRenderer.markdown(
                for: document,
                sensitiveValues: Self.localSensitiveValues
            )
            let reportURL = document.fileURL
                .deletingPathExtension()
                .appendingPathExtension("md")
            try Data(markdown.utf8).write(to: reportURL, options: .atomic)
            captureURL = document.fileURL
            self.reportURL = reportURL
            self.recorder = nil
            state = ProbeStateReducer.reduce(state, .captureStopped)
            lastEvent = "Hardware report generated"
        } catch {
            fail("Could not finish the report: \(error.localizedDescription)")
        }
    }

    private func recordWarning(_ value: String) async {
        lastEvent = value
        try? await recorder?.append(.warning(
            timestampNanoseconds: DispatchTime.now().uptimeNanoseconds,
            value: value
        ))
    }

    private func fail(_ message: String) {
        state = ProbeStateReducer.reduce(state, .failed(message))
        lastEvent = message
    }

    private func reveal(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private static var localSensitiveValues: [String] {
        [NSUserName(), NSHomeDirectory()].filter { !$0.isEmpty }
    }
}

private extension RemoteButton {
    var title: String {
        switch self {
        case .touchClick: "Click"
        case .menu: "Menu"
        case .home: "Home"
        case .playPause: "Play/Pause"
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .siri: "Siri"
        }
    }
}
