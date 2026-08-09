import Foundation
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

@Test func motionCaptureEncoderPreservesReportsAsJSONLines() throws {
    let reports = [
        SiriRemoteRawMotionReport(
            reportID: 7,
            bytes: Data([0x01, 0xFE]),
            timestampNanoseconds: 42
        ),
        SiriRemoteRawMotionReport(
            reportID: 9,
            bytes: Data([0x10]),
            timestampNanoseconds: 99
        ),
    ]

    let data = try SiriRemoteMotionCaptureEncoder.encode(reports)
    let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")

    #expect(lines.count == 2)
    let first = try #require(JSONSerialization.jsonObject(with: Data(lines[0].utf8)) as? [String: Any])
    let second = try #require(JSONSerialization.jsonObject(with: Data(lines[1].utf8)) as? [String: Any])
    #expect(first["reportID"] as? Int == 7)
    #expect(first["timestampNanoseconds"] as? Int == 42)
    #expect(first["bytes"] as? String == "Af4=")
    #expect(second["reportID"] as? Int == 9)
    #expect(second["bytes"] as? String == "EA==")
}
