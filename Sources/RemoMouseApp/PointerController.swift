import AppKit
import ApplicationServices
import RemoMouseDomain
import RemoMouseHardware

enum RemoMouseInputMode: String {
    case pointer = "Pointer"
    case scroll = "Scroll"
    case airPointer = "Air Pointer"
}

@MainActor
final class PointerController {
    var speed = 7.0
    private var profile = SiriRemoteErgonomicProfile.balanced
    private var lastTouch: SiriRemoteTouch?
    private var lastX: Double?
    private var lastY: Double?
    private var latestMultitouch: SiriRemoteMultitouchSample?
    private var lastButtonMask: UInt8 = 0
    private var clickSequence = SiriRemoteClickSequence(
        interval: NSEvent.doubleClickInterval,
        maximumDistance: 4
    )
    private var leftClickState = 1
    private var touchSession = SiriRemoteTouchSessionInterpreter()
    private var isDragging = false
    private var scrollGestureActive = false
    private var scrollMomentumTask: Task<Void, Never>?
    private var airPointerFilter = SiriRemoteAirPointerFilter()

    var isTrusted: Bool { AXIsProcessTrusted() }

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    func apply(profile: SiriRemoteErgonomicProfile) {
        releaseAll()
        self.profile = profile.validated()
        speed = self.profile.pointerSpeed
    }

    func handle(_ frame: SiriRemoteFrame) {
        updateButtons(frame.buttonMask)
        guard let touch = frame.touch else { return }
        handleTouch(touch)
    }

    func handle(_ element: SiriRemoteElementValue) {
        if let pressed = element.primaryButtonPressed {
            let mask = pressed ? lastButtonMask | 0x80 : lastButtonMask & ~0x80
            updateButtons(mask)
            return
        }
        guard element.logicalMaximum > element.logicalMinimum else { return }
        if element.usagePage == 0x01, element.usage == 0x30 {
            let x = normalized(element)
            if let lastX { move(dx: (x - lastX) * speed * 120, dy: 0) }
            lastX = x
        } else if element.usagePage == 0x01, element.usage == 0x31 {
            let y = normalized(element)
            if let lastY { move(dx: 0, dy: (y - lastY) * speed * 120) }
            lastY = y
        } else if element.usagePage == 0x0D, element.usage == 0x42, element.value == 0 {
            lastX = nil
            lastY = nil
        }
    }

    func handle(_ sample: SiriRemoteMultitouchSample, mode: RemoMouseInputMode) {
        if sample.isContact { cancelScrollMomentum() }
        latestMultitouch = sample.isContact ? sample : nil
        let actions = touchSession.update(
            sample: sample,
            physicalPressed: lastButtonMask & 0x80 != 0,
            profile: profile,
            forceScroll: sample.touchCount > 1 || mode == .scroll || mode == .airPointer
        )
        handle(actions)
    }

    func handle(_ sample: MotionSample) {
        guard let delta = airPointerFilter.update(sample) else { return }
        move(dx: delta.x * speed / 7, dy: delta.y * speed / 7)
    }

    func showMissionControl() {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(
            at: url,
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

    func releaseAll() {
        handle(touchSession.cancel())
        cancelScrollMomentum()
        if scrollGestureActive {
            scroll(.zero, phase: .ended, allowZero: true)
            scrollGestureActive = false
        }
        if lastButtonMask & 0x80 != 0 {
            postMouse(.leftMouseUp, button: .left, clickState: leftClickState)
        }
        if lastButtonMask & 0x20 != 0 { postMouse(.rightMouseUp, button: .right) }
        lastButtonMask = 0
        lastTouch = nil
        lastX = nil
        lastY = nil
        latestMultitouch = nil
        isDragging = false
        airPointerFilter.reset()
        clickSequence.reset()
        leftClickState = 1
    }

    private func handleTouch(_ touch: SiriRemoteTouch) {
        guard touch.isContact else {
            lastTouch = nil
            return
        }
        if let prior = lastTouch {
            let dx = touch.x - prior.x
            let dy = -(touch.y - prior.y)
            let distance = hypot(dx, dy)
            guard distance < 80 else {
                lastTouch = touch
                return
            }
            let acceleration = 1 + min(distance / 12, 2.5)
            move(dx: dx * speed * acceleration, dy: dy * speed * acceleration)
        }
        lastTouch = touch
    }

    private func updateButtons(_ mask: UInt8) {
        let changed = mask ^ lastButtonMask
        if changed & 0x80 != 0 {
            cancelScrollMomentum()
            let timestamp = ProcessInfo.processInfo.systemUptime
            let position = currentPointerLocation()
            if mask & 0x80 != 0 {
                leftClickState = clickSequence.press(
                    timestamp: timestamp,
                    x: position.x,
                    y: position.y
                )
            }
            postMouse(
                mask & 0x80 != 0 ? .leftMouseDown : .leftMouseUp,
                button: .left,
                clickState: leftClickState
            )
            if mask & 0x80 == 0 {
                _ = clickSequence.release(
                    timestamp: timestamp,
                    x: position.x,
                    y: position.y
                )
                isDragging = false
            }
            updateTouchSessionForPhysicalButton(
                pressed: mask & 0x80 != 0,
                timestamp: timestamp
            )
        }
        if changed & 0x20 != 0 {
            postMouse(mask & 0x20 != 0 ? .rightMouseDown : .rightMouseUp, button: .right)
        }
        lastButtonMask = mask
    }

    private func normalized(_ element: SiriRemoteElementValue) -> Double {
        Double(element.value - element.logicalMinimum) /
            Double(element.logicalMaximum - element.logicalMinimum)
    }

    private func move(dx: Double, dy: Double) {
        guard isTrusted else { return }
        let current = currentPointerLocation()
        let proposed = CGPoint(x: current.x + dx, y: current.y + dy)
        let target = DisplayCoordinateResolver.clamp(
            proposed,
            to: NSScreen.screens.map(\.frame)
        )
        let motion = SiriRemotePointerMotion(buttonMask: lastButtonMask)
        let eventType: CGEventType
        let button: CGMouseButton
        switch motion {
        case .moved:
            eventType = .mouseMoved
            button = .left
        case .leftDragged:
            eventType = .leftMouseDragged
            button = .left
        case .rightDragged:
            eventType = .rightMouseDragged
            button = .right
        }
        CGEvent(mouseEventSource: nil, mouseType: eventType, mouseCursorPosition: target, mouseButton: button)?
            .post(tap: .cghidEventTap)
    }

    private func updateTouchSessionForPhysicalButton(
        pressed: Bool,
        timestamp: TimeInterval
    ) {
        guard let sample = latestMultitouch, sample.isContact else { return }
        let synchronized = SiriRemoteMultitouchSample(
            timestamp: timestamp,
            x: sample.x,
            y: sample.y,
            velocityX: 0,
            velocityY: 0,
            pressure: sample.pressure,
            majorAxis: sample.majorAxis,
            minorAxis: sample.minorAxis,
            density: sample.density,
            state: sample.state,
            touchCount: sample.touchCount
        )
        handle(touchSession.update(
            sample: synchronized,
            physicalPressed: pressed,
            profile: profile
        ))
    }

    private func handle(_ actions: [SiriRemoteTouchSessionAction]) {
        for action in actions {
            switch action {
            case let .pointer(delta):
                move(dx: delta.x, dy: -delta.y)
            case .dragBegan:
                isDragging = true
            case let .drag(delta):
                move(dx: delta.x, dy: -delta.y)
            case let .scroll(delta, phase):
                let eventPhase: NSEvent.Phase
                switch phase {
                case .began: eventPhase = .began
                case .changed: eventPhase = .changed
                case .ended: eventPhase = .ended
                }
                scroll(delta, phase: eventPhase, allowZero: phase == .ended)
                scrollGestureActive = phase != .ended
            case .tap:
                postTapClick()
            case let .ended(momentum):
                if let momentum { startScrollMomentum(momentum) }
            }
        }
    }

    private func postTapClick() {
        let timestamp = ProcessInfo.processInfo.systemUptime
        let position = currentPointerLocation()
        let clickState = clickSequence.press(
            timestamp: timestamp,
            x: position.x,
            y: position.y
        )
        postMouse(.leftMouseDown, button: .left, clickState: clickState)
        postMouse(.leftMouseUp, button: .left, clickState: clickState)
        _ = clickSequence.release(
            timestamp: timestamp,
            x: position.x,
            y: position.y
        )
    }

    private func postMouse(_ type: CGEventType, button: CGMouseButton, clickState: Int = 1) {
        guard isTrusted else { return }
        let position = currentPointerLocation()
        guard let event = CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: position,
            mouseButton: button
        ) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: Int64(clickState))
        event.post(tap: .cghidEventTap)
    }

    private func currentPointerLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }


    private func startScrollMomentum(_ initialMomentum: SiriRemoteScrollMomentum) {
        cancelScrollMomentum()
        scrollMomentumTask = Task { @MainActor [weak self] in
            var momentum = initialMomentum
            var phase = NSEvent.Phase.began
            var lastTick = ProcessInfo.processInfo.systemUptime

            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .milliseconds(8))
                } catch {
                    return
                }
                let now = ProcessInfo.processInfo.systemUptime
                let elapsed = max(now - lastTick, 0)
                lastTick = now
                guard let delta = momentum.step(elapsed: elapsed) else {
                    self?.scroll(.zero, momentumPhase: .ended, allowZero: true)
                    self?.scrollMomentumTask = nil
                    return
                }
                guard delta != .zero else { continue }
                self?.scroll(delta, momentumPhase: phase)
                phase = .changed
            }
        }
    }

    private func cancelScrollMomentum() {
        guard scrollMomentumTask != nil else { return }
        scrollMomentumTask?.cancel()
        scrollMomentumTask = nil
        scroll(.zero, momentumPhase: .ended, allowZero: true)
    }

    private func scroll(
        _ delta: SiriRemotePixelDelta,
        phase: NSEvent.Phase = [],
        momentumPhase: NSEvent.Phase = [],
        allowZero: Bool = false
    ) {
        guard isTrusted else { return }
        let vertical = -delta.y
        let horizontal = delta.x
        guard allowZero || vertical != 0 || horizontal != 0 else { return }
        guard let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: vertical,
            wheel2: horizontal,
            wheel3: 0
        ) else { return }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.setIntegerValueField(
            .scrollWheelEventScrollPhase,
            value: Int64(phase.rawValue)
        )
        event.setIntegerValueField(
            .scrollWheelEventMomentumPhase,
            value: Int64(momentumPhase.rawValue)
        )
        event.post(tap: .cghidEventTap)
    }
}
