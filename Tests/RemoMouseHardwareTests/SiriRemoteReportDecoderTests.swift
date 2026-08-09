import Foundation
import Testing
@testable import RemoMouseHardware

@Test func decodesFirstGenerationButtonReport() {
    let frame = SiriRemoteReportDecoder.decode(Data([0xFA, 0xA8]))

    #expect(frame?.buttonMask == 0xA8)
    #expect(frame?.touch == nil)
}

@Test func recognizesStandardHIDPrimaryButtonElement() {
    let pressed = SiriRemoteElementValue(
        usagePage: 0x09,
        usage: 0x01,
        value: 1,
        logicalMinimum: 0,
        logicalMaximum: 1
    )
    let released = SiriRemoteElementValue(
        usagePage: 0x09,
        usage: 0x01,
        value: 0,
        logicalMinimum: 0,
        logicalMaximum: 1
    )

    #expect(pressed.primaryButtonPressed == true)
    #expect(released.primaryButtonPressed == false)
}

@Test func doesNotTreatOtherHIDButtonsAsPrimaryClick() {
    let secondary = SiriRemoteElementValue(
        usagePage: 0x09,
        usage: 0x02,
        value: 1,
        logicalMinimum: 0,
        logicalMaximum: 1
    )

    #expect(secondary.primaryButtonPressed == nil)
}

@Test func decodesTouchReportWithContact() {
    let bytes: [UInt8] = [
        1, 0x80, 50, 0, 0, 0,
        245, 1, 210, 0, 0, 12, 0,
    ]

    let frame = SiriRemoteReportDecoder.decode(Data(bytes))

    #expect(frame?.buttonMask == 0x80)
    #expect(frame?.touch?.x == 18)
    #expect(frame?.touch?.y == 22)
    #expect(frame?.touch?.isContact == true)
}

@Test func rejectsUnrelatedReports() {
    #expect(SiriRemoteReportDecoder.decode(Data([1, 2, 3])) == nil)
}

@Test func multitouchContactTracksActiveStates() {
    #expect(SiriRemoteMultitouchSample(x: 0, y: 0, pressure: 1, state: 4, touchCount: 1).isContact)
    #expect(!SiriRemoteMultitouchSample(x: 0, y: 0, pressure: 0, state: 0, touchCount: 0).isContact)
}

@Test func buttonInterpreterEmitsCommandsOnlyOnPressEdges() {
    var interpreter = SiriRemoteButtonInterpreter()

    #expect(interpreter.commands(for: 0x08) == [.toggleMode])
    #expect(interpreter.commands(for: 0x08).isEmpty)
    #expect(interpreter.commands(for: 0).isEmpty)
    #expect(interpreter.commands(for: 0x12) == [.toggleEnabled, .adjustSpeed(1)])
}

@Test func scrollFilterRejectsStationaryJitter() {
    var filter = SiriRemoteScrollFilter()

    for delta in [0.0003, -0.0004, 0.0002, -0.0002] {
        #expect(filter.update(dx: delta, dy: delta, scale: 240) == .zero)
    }
}

@Test func scrollFilterAccumulatesPreciseVerticalMotionWithoutCrossAxisWobble() {
    var filter = SiriRemoteScrollFilter()
    var output = SiriRemotePixelDelta.zero

    for _ in 0..<12 {
        output += filter.update(dx: 0.001, dy: 0.004, scale: 180)
    }

    #expect(output.x == 0)
    #expect(output.y > 0)
    #expect(output.y < 10)
}

@Test func scrollMomentumRequiresARecentDeliberateSwipe() {
    var recent = SiriRemoteScrollFilter()
    _ = recent.update(dx: 0, dy: 0.02, scale: 200, timestamp: 1.00)
    _ = recent.update(dx: 0, dy: 0.03, scale: 200, timestamp: 1.02)
    #expect(recent.end(timestamp: 1.03) != nil)

    var stale = SiriRemoteScrollFilter()
    _ = stale.update(dx: 0, dy: 0.02, scale: 200, timestamp: 1.00)
    _ = stale.update(dx: 0, dy: 0.03, scale: 200, timestamp: 1.02)
    #expect(stale.end(timestamp: 1.30) == nil)
}

@Test func scrollMomentumDecaysWithoutReversingAndTerminates() throws {
    var momentum = SiriRemoteScrollMomentum(velocityX: 0, velocityY: 300)
    var windows: [Int32] = []

    for _ in 0..<4 {
        var windowTotal: Int32 = 0
        for _ in 0..<10 {
            guard let delta = momentum.step(elapsed: 0.008) else { break }
            #expect(delta.y >= 0)
            windowTotal += abs(delta.y)
        }
        windows.append(windowTotal)
    }

    #expect(windows[0] > windows[1])
    #expect(windows[1] >= windows[2])
    for _ in 0..<100 {
        if momentum.step(elapsed: 0.008) == nil { break }
    }
    #expect(momentum.step(elapsed: 0.008) == nil)
}

@Test func clickGuardStabilizesPressThenAllowsDrag() {
    var guardState = SiriRemoteClickGuard(stabilizationInterval: 0.12)

    guardState.setPressed(true, timestamp: 10)
    #expect(guardState.suppressesMotion(timestamp: 10.08))
    #expect(!guardState.suppressesMotion(timestamp: 10.13))
    guardState.setPressed(false, timestamp: 10.14)
    #expect(!guardState.suppressesMotion(timestamp: 10.15))
}

@Test func rightEdgeVerticalGestureLocksToScrollForContactLifetime() {
    var filter = SiriRemoteTouchIntentFilter(edgeWidth: 0.18, activationDistance: 0.024)
    #expect(filter.update(x: 0.90, y: 0.20, isContact: true) == .pending)
    #expect(filter.update(x: 0.90, y: 0.21, isContact: true) == .pending)
    #expect(filter.update(x: 0.91, y: 0.25, isContact: true) == .verticalScroll)
    #expect(filter.update(x: 0.70, y: 0.30, isContact: true) == .verticalScroll)
    #expect(filter.update(x: 0.70, y: 0.30, isContact: false) == .ended)
}

@Test func rightEdgeHorizontalGestureLocksToPointer() {
    var filter = SiriRemoteTouchIntentFilter(edgeWidth: 0.18, activationDistance: 0.024)
    #expect(filter.update(x: 0.90, y: 0.20, isContact: true) == .pending)
    #expect(filter.update(x: 0.94, y: 0.20, isContact: true) == .pointer)
    #expect(filter.update(x: 0.95, y: 0.25, isContact: true) == .pointer)
}

@Test func centerGestureNeverBecomesEdgeScroll() {
    var filter = SiriRemoteTouchIntentFilter(edgeWidth: 0.18, activationDistance: 0.024)
    _ = filter.update(x: 0.50, y: 0.20, isContact: true)
    #expect(filter.update(x: 0.50, y: 0.40, isContact: true) == .pointer)
}


@Test func clickSequenceUsesSystemStyleCountsWithinTimeAndDistance() {
    var sequence = SiriRemoteClickSequence(interval: 0.5, maximumDistance: 4)

    #expect(sequence.press(timestamp: 10, x: 100, y: 100) == 1)
    #expect(sequence.release(timestamp: 10.05, x: 100, y: 100) == 1)
    #expect(sequence.press(timestamp: 10.30, x: 102, y: 101) == 2)
    #expect(sequence.release(timestamp: 10.35, x: 102, y: 101) == 2)
    #expect(sequence.press(timestamp: 10.60, x: 102, y: 101) == 3)
}

@Test func clickSequenceResetsAfterDelayOrPointerTravel() {
    var sequence = SiriRemoteClickSequence(interval: 0.5, maximumDistance: 4)

    _ = sequence.press(timestamp: 10, x: 100, y: 100)
    _ = sequence.release(timestamp: 10.05, x: 100, y: 100)
    #expect(sequence.press(timestamp: 10.60, x: 100, y: 100) == 1)
    _ = sequence.release(timestamp: 10.65, x: 100, y: 100)
    #expect(sequence.press(timestamp: 10.80, x: 110, y: 100) == 1)
}

@Test func pointerMotionReflectsHeldGeneratedButton() {
    #expect(SiriRemotePointerMotion(buttonMask: 0) == .moved)
    #expect(SiriRemotePointerMotion(buttonMask: 0x80) == .leftDragged)
    #expect(SiriRemotePointerMotion(buttonMask: 0x20) == .rightDragged)
}
