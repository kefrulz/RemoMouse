import Testing
@testable import RemoMouseHardware

@Test func pointerFilterRejectsLandingAndLargeThumbJitter() {
    var filter = SiriRemotePointerFilter()
    let profile = SiriRemoteErgonomicProfile.balanced

    #expect(filter.update(
        dx: 0,
        dy: 0,
        contactArea: 0.012,
        timestamp: 1,
        profile: profile
    ) == .zero)
    #expect(filter.update(
        dx: 0.0003,
        dy: -0.0002,
        contactArea: 0.012,
        timestamp: 1.01,
        profile: profile
    ) == .zero)
}

@Test func pointerFilterKeepsSlowMotionAndAcceleratesFastTravel() {
    var slow = SiriRemotePointerFilter()
    var fast = SiriRemotePointerFilter()
    let profile = SiriRemoteErgonomicProfile.balanced
    _ = slow.update(dx: 0, dy: 0, timestamp: 1, profile: profile)
    _ = fast.update(dx: 0, dy: 0, timestamp: 1, profile: profile)

    let slowDelta = slow.update(
        dx: 0.002,
        dy: 0,
        contactArea: 0.004,
        timestamp: 1.01,
        profile: profile
    )
    let fastDelta = fast.update(
        dx: 0.04,
        dy: 0,
        velocityX: 2,
        contactArea: 0.004,
        timestamp: 1.01,
        profile: profile
    )

    #expect(slowDelta.x > 0)
    #expect(fastDelta.x / 0.04 > slowDelta.x / 0.002)
}

@Test func pointerFilterResetsAfterGapAndReversal() {
    var filter = SiriRemotePointerFilter()
    let profile = SiriRemoteErgonomicProfile.balanced
    _ = filter.update(dx: 0, dy: 0, timestamp: 1, profile: profile)
    _ = filter.update(dx: 0.02, dy: 0, timestamp: 1.01, profile: profile)

    #expect(filter.update(dx: -0.02, dy: 0, timestamp: 1.02, profile: profile).x < 0)
    #expect(filter.update(dx: 0.20, dy: 0, timestamp: 1.30, profile: profile) == .zero)
}

@Test func pointerFilterRejectsNonfiniteSamples() {
    var filter = SiriRemotePointerFilter()
    let profile = SiriRemoteErgonomicProfile.balanced
    _ = filter.update(dx: 0, dy: 0, timestamp: 1, profile: profile)
    #expect(filter.update(dx: .nan, dy: 0, timestamp: 1.01, profile: profile) == .zero)
}
