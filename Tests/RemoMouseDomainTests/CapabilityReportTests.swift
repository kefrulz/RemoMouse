import Testing
@testable import RemoMouseDomain

@Test func capabilityReportSortsAndDeduplicatesCollections() {
    let report = CapabilityReport(
        device: nil,
        transport: "CoreHID",
        observedButtons: [.menu, .touchClick, .menu],
        hasTouch: true,
        hasMotion: false,
        hasBattery: false,
        reportIDs: [7, 1, 7],
        warnings: ["zeta", "alpha", "zeta"]
    )

    #expect(report.observedButtons == [.menu, .touchClick])
    #expect(report.reportIDs == [1, 7])
    #expect(report.warnings == ["alpha", "zeta"])
}
