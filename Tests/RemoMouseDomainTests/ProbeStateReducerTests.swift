import RemoMouseDomain
import Testing

@Test func successfulProbeTracksCapabilitiesAndCompletes() {
    let final = [
        ProbeAction.started,
        .gameControllerConnected,
        .eventObserved(.touch),
        .captureStopped,
    ].reduce(ProbeState.idle, ProbeStateReducer.reduce)

    #expect(final.phase == .complete)
    #expect(final.observed.contains(.gameController))
    #expect(final.observed.contains(.touch))
    #expect(final.failureMessage == nil)
}

@Test func coreHIDOnlyRouteCanCaptureAndStop() {
    let final = [
        ProbeAction.started,
        .coreHIDConnected,
        .captureStopped,
    ].reduce(ProbeState.idle, ProbeStateReducer.reduce)

    #expect(final.phase == .complete)
    #expect(final.observed == [.coreHID])
}

@Test func stopDuringDiscoveryCompletesCleanly() {
    let final = [
        ProbeAction.started,
        .captureStopped,
    ].reduce(ProbeState.idle, ProbeStateReducer.reduce)

    #expect(final.phase == .complete)
    #expect(final.observed.isEmpty)
}

@Test func retryClearsFailureAndPriorObservations() {
    let failed = [
        ProbeAction.started,
        .eventObserved(.touch),
        .failed("Bluetooth unavailable"),
    ].reduce(ProbeState.idle, ProbeStateReducer.reduce)

    #expect(failed.phase == .failed)
    #expect(failed.failureMessage == "Bluetooth unavailable")

    let retried = ProbeStateReducer.reduce(failed, .retry)
    #expect(retried == ProbeState(phase: .discovering))
}
