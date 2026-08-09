import Foundation
import RemoMouseCapture
import RemoMouseDomain
import Testing

@Test func recorderWritesOrderedJSONLines() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let recorder = try EventRecorder(directory: folder)
    try await recorder.append(.note(timestampNanoseconds: 3, value: "menu pressed"))
    try await recorder.append(.remote(.button(
        timestampNanoseconds: 2,
        button: .menu,
        isPressed: true
    )))

    let document = try await recorder.finish()

    #expect(document.records.map(\.timestampNanoseconds) == [2, 3])
    #expect(document.fileURL.pathExtension == "remocapture")
}

@Test func recorderRedactsBeforeWritingAndWarnsOnlyOnceAtLimit() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let secret = "AA:BB:CC:DD:EE:FF"
    let recorder = try EventRecorder(
        directory: folder,
        sensitiveValues: [secret],
        maxHIDReports: 1
    )
    try await recorder.append(.note(timestampNanoseconds: 1, value: secret))
    try await recorder.append(.hidReport(
        timestampNanoseconds: 2,
        deviceToken: "device",
        reportID: 1,
        bytes: Data([1])
    ))
    try await recorder.append(.hidReport(
        timestampNanoseconds: 3,
        deviceToken: "device",
        reportID: 2,
        bytes: Data([2])
    ))
    try await recorder.append(.hidReport(
        timestampNanoseconds: 4,
        deviceToken: "device",
        reportID: 3,
        bytes: Data([3])
    ))

    let document = try await recorder.finish()
    let diskText = try String(contentsOf: document.fileURL, encoding: .utf8)

    #expect(!diskText.contains(secret))
    #expect(document.records.filter(\.isHIDReport).count == 1)
    #expect(document.records.filter { $0.warningValue == "Raw report capture limit reached" }.count == 1)
}

@Test func interruptedCaptureRecoversCompleteLinesAndOneWarning() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let partial = folder.appending(path: "interrupted.partial")
    let encoder = JSONEncoder()
    let complete = try encoder.encode(CaptureRecord.note(timestampNanoseconds: 1, value: "safe"))
    var bytes = complete
    bytes.append(0x0A)
    bytes.append(contentsOf: Data("{broken".utf8))
    try bytes.write(to: partial)

    let recovered = try EventRecorder.recoverPartialCaptures(in: folder)

    #expect(recovered.count == 1)
    #expect(recovered[0].document.records.count == 1)
    #expect(recovered[0].warnings == ["Ignored malformed trailing capture data"])
}
