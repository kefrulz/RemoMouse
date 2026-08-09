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
    private var lastTouch: SiriRemoteTouch?
    private var lastX: Double?
    private var lastY: Double?
    private var lastMultitouch: SiriRemoteMultitouchSample?
    private var lastButtonMask: UInt8 = 0
    private var scrollFilter = SiriRemoteScrollFilter()
    private var clickGuard = SiriRemoteClickGuard()
    private var clickSequence = SiriRemoteClickSequence(
        interval: NSEvent.doubleClickInterval,
        maximumDistance: 4
    )
    private var leftClickState = 1
    private var touchIntentFilter = SiriRemoteTouchIntentFilter()
    private var scrollGestureActive = false
    private var scrollMomentumTask: Task<Void, Never>?
    private var smoothedPointerX = 0.0
    private var smoothedPointerY = 0.0
    private var lastPointerTimestamp: TimeInterval?
    private var airPointerFilter = SiriRemoteAirPointerFilter()

    var isTrusted: Bool { AXIsProcessTrusted() }

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    func handle(_ frame: SiriRemoteFrame) {
        updateButtons(frame.buttonMask)
        guard let touch = frame.touch else { return }
        handleTouch(touch)
    }

    func handle(_ element: SiriRemoteElementValue) {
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
        let timestamp = ProcessInfo.processInfo.systemUptime
        guard sample.isContact else {
            finishScrollGesture(timestamp: timestamp)
            lastMultitouch = nil
            smoothedPointerX = 0
            smoothedPointerY = 0
            lastPointerTimestamp = nil
            touchIntentFilter.reset()
            return
        }
        let touchIntent = touchIntentFilter.update(
            x: sample.x,
            y: sample.y,
            isContact: true
        )
        guard let prior = lastMultitouch else {
            cancelScrollMomentum()
            smoothedPointerX = 0
            smoothedPointerY = 0
            lastPointerTimestamp = sample.timestamp > 0 ? sample.timestamp : timestamp
            lastMultitouch = sample
            return
        }

        let dx = sample.x - prior.x
        let dy = sample.y - prior.y
        guard abs(dx) < 0.35, abs(dy) < 0.35 else {
            lastMultitouch = sample
            return
        }

        if clickGuard.suppressesMotion(timestamp: timestamp) {
            lastMultitouch = sample
            return
        }

        if sample.touchCount > 1 || mode == .scroll || mode == .airPointer || touchIntent == .verticalScroll {
            let pixels = scrollFilter.update(
                dx: dx,
                dy: dy,
                contactArea: sample.contactArea,
                scale: speed * 28,
                timestamp: timestamp
            )
            if pixels != .zero {
                scroll(
                    pixels,
                    phase: scrollGestureActive ? .changed : .began
                )
                scrollGestureActive = true
            }
        } else if touchIntent == .pointer {
            let distance = hypot(dx, dy)
            let areaFactor = min(max((sample.contactArea - 0.002) / 0.010, 0), 1)
            let deadZone = 0.00045 + areaFactor * 0.00075
            let sampleTimestamp = sample.timestamp > 0 ? sample.timestamp : timestamp
            let elapsed = max(sampleTimestamp - (lastPointerTimestamp ?? sampleTimestamp), 1.0 / 240.0)
            lastPointerTimestamp = sampleTimestamp
            guard distance >= deadZone else {
                lastMultitouch = sample
                return
            }

            let measuredVelocity = min(distance / elapsed, 3)
            let hardwareVelocity = min(hypot(sample.velocityX, sample.velocityY), 3)
            let velocity = max(measuredVelocity, hardwareVelocity)
            let gain = 0.92 + min(velocity * 0.75, 1.88)
            let smoothing = min(max(0.30 + velocity * 0.16 - areaFactor * 0.08, 0.22), 0.76)
            smoothedPointerX += (dx - smoothedPointerX) * smoothing
            smoothedPointerY += (dy - smoothedPointerY) * smoothing
            move(dx: smoothedPointerX * speed * 105 * gain,
                 dy: -smoothedPointerY * speed * 105 * gain)
        }
        lastMultitouch = sample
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
        lastMultitouch = nil
        smoothedPointerX = 0
        smoothedPointerY = 0
        lastPointerTimestamp = nil
        airPointerFilter.reset()
        scrollFilter.reset()
        touchIntentFilter.reset()
        clickGuard.setPressed(false, timestamp: ProcessInfo.processInfo.systemUptime)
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
            clickGuard.setPressed(
                mask & 0x80 != 0,
                timestamp: timestamp
            )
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
            }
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
        let target = CGPoint(x: current.x + dx, y: current.y + dy)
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


    private func finishScrollGesture(timestamp: TimeInterval) {
        let momentum = scrollGestureActive ? scrollFilter.end(timestamp: timestamp) : nil
        if scrollGestureActive {
            scroll(.zero, phase: .ended, allowZero: true)
            scrollGestureActive = false
        }
        scrollFilter.reset()
        if let momentum {
            startScrollMomentum(momentum)
        }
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
