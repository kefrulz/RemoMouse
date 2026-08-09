import Testing
@testable import RemoMouseHardware

@Test func fitterBoundsRailAndDeadZoneFromNoisyLargeThumbSamples() {
    let result = SiriRemoteCalibrationFitter.fit(
        stationaryDeltas: [0.0002, 0.0005, 0.0007],
        contactAreas: [0.004, 0.010, 0.014],
        clickTravel: [0.008, 0.012],
        scrollStarts: [0.86, 0.89, 0.91]
    )

    #expect((0.0002...0.0015).contains(result.pointerDeadZone))
    #expect((0.14...0.24).contains(result.railWidth))
    #expect((0.02...0.08).contains(result.dragThreshold))
}

@Test func fitterIgnoresNonfiniteSamplesAndFallsBackWhenEmpty() {
    #expect(SiriRemoteCalibrationFitter.fit(
        stationaryDeltas: [],
        contactAreas: [],
        clickTravel: [],
        scrollStarts: []
    ) == .balanced)

    let result = SiriRemoteCalibrationFitter.fit(
        stationaryDeltas: [.nan, 0.0004],
        contactAreas: [.infinity, 0.006],
        clickTravel: [.nan, 0.02],
        scrollStarts: [.infinity, 0.88]
    )
    #expect(result == result.validated())
}
