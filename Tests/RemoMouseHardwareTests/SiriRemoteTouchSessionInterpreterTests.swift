import Foundation
import Testing
@testable import RemoMouseHardware

private func touch(
    _ time: TimeInterval,
    _ x: Double,
    _ y: Double,
    area: Double = 0.006,
    contact: Bool = true
) -> SiriRemoteMultitouchSample {
    SiriRemoteMultitouchSample(
        timestamp: time,
        x: x,
        y: y,
        pressure: contact ? 1 : 0,
        majorAxis: area,
        minorAxis: 1,
        state: contact ? 4 : 0,
        touchCount: contact ? 1 : 0
    )
}

@Test func rightRailVerticalIntentLocksForWholeContact() {
    var interpreter = SiriRemoteTouchSessionInterpreter()
    let profile = SiriRemoteErgonomicProfile.balanced

    #expect(interpreter.update(sample: touch(1, 0.90, 0.20), physicalPressed: false, profile: profile).isEmpty)
    #expect(interpreter.state == .scrollPending)
    _ = interpreter.update(sample: touch(1.02, 0.90, 0.25), physicalPressed: false, profile: profile)
    #expect(interpreter.state == .scrolling)
    _ = interpreter.update(sample: touch(1.04, 0.70, 0.30), physicalPressed: false, profile: profile)
    #expect(interpreter.state == .scrolling)
}

@Test func rightRailInwardTravelEscapesToPointer() {
    var interpreter = SiriRemoteTouchSessionInterpreter()
    let profile = SiriRemoteErgonomicProfile.balanced

    _ = interpreter.update(sample: touch(1, 0.90, 0.20), physicalPressed: false, profile: profile)
    _ = interpreter.update(sample: touch(1.02, 0.84, 0.205), physicalPressed: false, profile: profile)
    #expect(interpreter.state == .aiming)
    let actions = interpreter.update(sample: touch(1.04, 0.80, 0.205), physicalPressed: false, profile: profile)
    #expect(actions.containsPointer)
}

@Test func centerContactNeverBecomesScroll() {
    var interpreter = SiriRemoteTouchSessionInterpreter()
    let profile = SiriRemoteErgonomicProfile.balanced

    _ = interpreter.update(sample: touch(1, 0.50, 0.20), physicalPressed: false, profile: profile)
    _ = interpreter.update(sample: touch(1.02, 0.50, 0.50), physicalPressed: false, profile: profile)
    #expect(interpreter.state == .aiming)
}

@Test func physicalCompressionDoesNotMovePointer() {
    var interpreter = SiriRemoteTouchSessionInterpreter()
    let profile = SiriRemoteErgonomicProfile.balanced

    _ = interpreter.update(sample: touch(1, 0.50, 0.50), physicalPressed: false, profile: profile)
    let actions = interpreter.update(
        sample: touch(1.02, 0.505, 0.495, area: 0.014),
        physicalPressed: true,
        profile: profile
    )
    #expect(interpreter.state == .pressed)
    #expect(!actions.containsPointer)
    #expect(!actions.containsDrag)
}

@Test func deliberatePressedTravelBeginsSmoothDrag() {
    var interpreter = SiriRemoteTouchSessionInterpreter()
    let profile = SiriRemoteErgonomicProfile.balanced

    _ = interpreter.update(sample: touch(1, 0.50, 0.50), physicalPressed: false, profile: profile)
    _ = interpreter.update(sample: touch(1.01, 0.50, 0.50), physicalPressed: true, profile: profile)
    let began = interpreter.update(sample: touch(1.13, 0.55, 0.50), physicalPressed: true, profile: profile)
    #expect(interpreter.state == .dragging)
    #expect(began.containsDragBegan)
    let moved = interpreter.update(sample: touch(1.15, 0.58, 0.50), physicalPressed: true, profile: profile)
    #expect(moved.containsDrag)
}

@Test func clickDuringPendingScrollCancelsScroll() {
    var interpreter = SiriRemoteTouchSessionInterpreter()
    let profile = SiriRemoteErgonomicProfile.balanced

    _ = interpreter.update(sample: touch(1, 0.90, 0.20), physicalPressed: false, profile: profile)
    _ = interpreter.update(sample: touch(1.02, 0.90, 0.20), physicalPressed: true, profile: profile)
    #expect(interpreter.state == .pressed)
}

@Test func liftEndsScrollExactlyOnce() {
    var interpreter = SiriRemoteTouchSessionInterpreter()
    let profile = SiriRemoteErgonomicProfile.balanced

    _ = interpreter.update(sample: touch(1, 0.90, 0.20), physicalPressed: false, profile: profile)
    _ = interpreter.update(sample: touch(1.02, 0.90, 0.26), physicalPressed: false, profile: profile)
    let ended = interpreter.update(sample: touch(1.04, 0, 0, contact: false), physicalPressed: false, profile: profile)
    let repeated = interpreter.update(sample: touch(1.06, 0, 0, contact: false), physicalPressed: false, profile: profile)

    #expect(ended.scrollEndCount == 1)
    #expect(repeated.scrollEndCount == 0)
}

private extension Array where Element == SiriRemoteTouchSessionAction {
    var containsPointer: Bool { contains { if case .pointer = $0 { true } else { false } } }
    var containsDrag: Bool { contains { if case .drag = $0 { true } else { false } } }
    var containsDragBegan: Bool { contains { if case .dragBegan = $0 { true } else { false } } }
    var scrollEndCount: Int {
        count { if case .scroll(_, .ended) = $0 { true } else { false } }
    }
}
