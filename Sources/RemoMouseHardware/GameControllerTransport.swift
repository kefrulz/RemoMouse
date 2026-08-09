import Foundation
import GameController
import RemoMouseDomain

private struct MainActorTransfer<Value>: @unchecked Sendable {
    let value: Value
}

@MainActor
public final class GameControllerTransport: RemoteTransport {
    public nonisolated let name = "GameController"

    private var controller: GCController?
    private var continuation: AsyncThrowingStream<RemoteEvent, any Error>.Continuation?
    private var notificationTokens: [NSObjectProtocol] = []
    private var previousSample = GameControllerSample.neutral
    private var observedButtons = Set<RemoteButton>()
    private var hasTouch = false
    private var hasMotion = false

    public init() {}

    public func events() async -> AsyncThrowingStream<RemoteEvent, any Error> {
        let pair = AsyncThrowingStream<RemoteEvent, any Error>.makeStream()
        continuation?.finish()
        continuation = pair.continuation
        GCController.shouldMonitorBackgroundEvents = true
        installObserversIfNeeded()
        GCController.controllers().forEach(consider)
        GCController.startWirelessControllerDiscovery {}
        return pair.stream
    }

    public func capabilities() async throws -> CapabilityReport {
        CapabilityReport(
            device: controller.map { _ in identity },
            transport: name,
            observedButtons: Array(observedButtons),
            hasTouch: hasTouch,
            hasMotion: hasMotion,
            hasBattery: false,
            reportIDs: [],
            warnings: controller == nil ? ["No first-generation Siri Remote detected"] : []
        )
    }

    public func stop() async {
        GCController.stopWirelessControllerDiscovery()
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
        notificationTokens.removeAll()
        clearHandlers()
        controller = nil
        continuation?.finish()
        continuation = nil
        previousSample = .neutral
    }

    private var identity: DeviceIdentity {
        DeviceIdentity(
            token: "gamecontroller-first-generation",
            generation: .firstGeneration,
            transport: name
        )
    }

    private func installObserversIfNeeded() {
        guard notificationTokens.isEmpty else { return }
        let center = NotificationCenter.default
        notificationTokens.append(center.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let connected = notification.object as? GCController else { return }
            let transfer = MainActorTransfer(value: connected)
            Task { @MainActor [weak self] in self?.consider(transfer.value) }
        })
        notificationTokens.append(center.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let disconnected = notification.object as? GCController else { return }
            let transfer = MainActorTransfer(value: disconnected)
            Task { @MainActor [weak self] in self?.didDisconnect(transfer.value) }
        })
    }

    private func consider(_ candidate: GCController) {
        guard controller == nil,
              candidate.productCategory == GCProductCategorySiriRemote1stGen
                || candidate.productCategory == GCProductCategoryCoalescedRemote,
              let microGamepad = candidate.microGamepad
        else { return }

        controller = candidate
        microGamepad.reportsAbsoluteDpadValues = true
        microGamepad.allowsRotation = false
        microGamepad.valueChangedHandler = { [weak self] gamepad, _ in
            let sample = Self.sample(controller: candidate, microGamepad: gamepad)
            Task { @MainActor [weak self] in self?.consume(sample) }
        }
        if candidate.motion?.sensorsRequireManualActivation == true {
            candidate.motion?.sensorsActive = true
        }
        candidate.motion?.valueChangedHandler = { [weak self] motion in
            let sample = Self.sample(
                controller: candidate,
                microGamepad: microGamepad,
                motion: motion
            )
            Task { @MainActor [weak self] in self?.consume(sample) }
        }
        previousSample = Self.sample(controller: candidate, microGamepad: microGamepad)
        continuation?.yield(.connected(identity))
    }

    private func didDisconnect(_ disconnected: GCController) {
        guard disconnected === controller else { return }
        clearHandlers()
        controller = nil
        previousSample = .neutral
        continuation?.yield(.disconnected(reason: "GameController disconnected"))
    }

    private func consume(_ sample: GameControllerSample) {
        let events = GameControllerEventMapper.map(
            previous: previousSample,
            current: sample,
            timestampNanoseconds: DispatchTime.now().uptimeNanoseconds
        )
        previousSample = sample
        for event in events {
            observe(event)
            continuation?.yield(event)
        }
    }

    private func observe(_ event: RemoteEvent) {
        switch event {
        case .touch:
            hasTouch = true
        case let .button(_, button, _):
            observedButtons.insert(button)
        case .motion:
            hasMotion = true
        default:
            break
        }
    }

    private func clearHandlers() {
        controller?.microGamepad?.valueChangedHandler = nil
        controller?.motion?.valueChangedHandler = nil
        if controller?.motion?.sensorsRequireManualActivation == true {
            controller?.motion?.sensorsActive = false
        }
    }

    private static func sample(
        controller: GCController,
        microGamepad: GCMicroGamepad,
        motion: GCMotion? = nil
    ) -> GameControllerSample {
        let dpad = microGamepad.dpad
        let touchedInput = dpad as? any GCTouchedStateInput
        let isTouching = touchedInput?.isTouched
            ?? (dpad.xAxis.value != 0 || dpad.yAxis.value != 0)
        let motionVector = motion.map {
            ControllerMotionVector(
                gravityX: $0.gravity.x,
                gravityY: $0.gravity.y,
                gravityZ: $0.gravity.z,
                rotationX: $0.rotationRate.x,
                rotationY: $0.rotationRate.y,
                rotationZ: $0.rotationRate.z
            )
        }

        return GameControllerSample(
            x: Double(dpad.xAxis.value),
            y: Double(dpad.yAxis.value),
            isTouching: isTouching,
            buttonA: microGamepad.buttonA.isPressed,
            buttonX: microGamepad.buttonX.isPressed,
            buttonMenu: microGamepad.buttonMenu.isPressed,
            buttonHome: controller.physicalInputProfile.buttons[GCInputButtonHome]?.isPressed ?? false,
            motion: motionVector
        )
    }
}
