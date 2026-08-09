import Testing
@testable import RemoMouseHardware

@Test func motionCaptureStopsAtReportAndByteLimits() {
    var budget = SiriRemoteMotionCaptureBudget(maxReports: 2, maxBytes: 8)

    #expect(budget.record(byteCount: 4) == .accepted)
    #expect(budget.record(byteCount: 4) == .accepted)
    #expect(budget.record(byteCount: 1) == .limitReached)
    #expect(budget.record(byteCount: 1) == .ignored)
    #expect(budget.reportCount == 2)
    #expect(budget.byteCount == 8)
}
