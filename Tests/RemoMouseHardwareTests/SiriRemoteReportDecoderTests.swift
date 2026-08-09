import Foundation
import Testing
@testable import RemoMouseHardware

@Test func decodesFirstGenerationButtonReport() {
    let frame = SiriRemoteReportDecoder.decode(Data([0xFA, 0xA8]))

    #expect(frame?.buttonMask == 0xA8)
    #expect(frame?.touch == nil)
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
