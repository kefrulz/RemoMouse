import AppKit
import ApplicationServices
import RemoMouseHardware

enum RemoMouseInputMode: String {
    case pointer = "Pointer"
    case scroll = "Scroll"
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
    private var touchIntentFilter = SiriRemoteTouchIntentFilter()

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
        guard sample.isContact else {
            lastMultitouch = nil
            scrollFilter.reset()
            touchIntentFilter.reset()
            return
        }
        let touchIntent = touchIntentFilter.update(
            x: sample.x,
            y: sample.y,
            isContact: true
        )
        guard let prior = lastMultitouch else {
            lastMultitouch = sample
            return
        }

        let dx = sample.x - prior.x
        let dy = sample.y - prior.y
        guard abs(dx) < 0.35, abs(dy) < 0.35 else {
            lastMultitouch = sample
            return
        }

        if clickGuard.suppressesMotion(timestamp: ProcessInfo.processInfo.systemUptime) {
            lastMultitouch = sample
            return
        }

        if sample.touchCount > 1 || mode == .scroll || touchIntent == .verticalScroll {
            let pixels = scrollFilter.update(dx: dx, dy: dy, scale: speed * 28)
            scroll(pixels)
        } else {
            let distance = hypot(dx, dy)
            let acceleration = 1 + min(distance * 14, 2.5)
            move(dx: dx * speed * 120 * acceleration,
                 dy: -dy * speed * 120 * acceleration)
        }
        lastMultitouch = sample
    }

    func showMissionControl() {
        guard isTrusted else { return }
        CGEvent(keyboardEventSource: nil, virtualKey: 160, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: nil, virtualKey: 160, keyDown: false)?.post(tap: .cghidEventTap)
    }

    func releaseAll() {
        if lastButtonMask & 0x80 != 0 { postMouse(.leftMouseUp, button: .left) }
        if lastButtonMask & 0x20 != 0 { postMouse(.rightMouseUp, button: .right) }
        lastButtonMask = 0
        lastTouch = nil
        lastX = nil
        lastY = nil
        lastMultitouch = nil
        scrollFilter.reset()
        touchIntentFilter.reset()
        clickGuard.setPressed(false, timestamp: ProcessInfo.processInfo.systemUptime)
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
            clickGuard.setPressed(
                mask & 0x80 != 0,
                timestamp: ProcessInfo.processInfo.systemUptime
            )
            postMouse(mask & 0x80 != 0 ? .leftMouseDown : .leftMouseUp, button: .left)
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
        let current = NSEvent.mouseLocation
        let screenHeight = NSScreen.screens.first?.frame.height ?? 0
        let quartzCurrent = CGPoint(x: current.x, y: screenHeight - current.y)
        let target = CGPoint(x: quartzCurrent.x + dx, y: quartzCurrent.y + dy)
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: target, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    private func postMouse(_ type: CGEventType, button: CGMouseButton) {
        guard isTrusted else { return }
        let current = NSEvent.mouseLocation
        let screenHeight = NSScreen.screens.first?.frame.height ?? 0
        let position = CGPoint(x: current.x, y: screenHeight - current.y)
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: position, mouseButton: button)?
            .post(tap: .cghidEventTap)
    }


    private func scroll(_ delta: SiriRemotePixelDelta) {
        guard isTrusted else { return }
        let vertical = -delta.y
        let horizontal = delta.x
        guard vertical != 0 || horizontal != 0 else { return }
        CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: vertical,
            wheel2: horizontal,
            wheel3: 0
        )?.post(tap: .cghidEventTap)
    }
}
