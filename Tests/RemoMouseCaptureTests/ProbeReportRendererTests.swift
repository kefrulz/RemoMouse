import Foundation
import RemoMouseCapture
import RemoMouseDomain
import RemoMouseHardware
import Testing

@Test func metadataSeparatesMarketingVersionAndBuild() {
    let metadata = ProbeMetadata.fromOperatingSystemVersionString(
        "Version 26.5.1 (Build 25F80)",
        appVersion: "1.0"
    )

    #expect(metadata.osVersion == "macOS 26.5.1")
    #expect(metadata.osBuild == "25F80")
}

@Test func rendererProducesDeterministicCapabilityReport() throws {
    let document = CaptureDocument(
        fileURL: URL(filePath: "/tmp/test.remocapture"),
        metadata: .init(osVersion: "macOS 26.5.1", osBuild: "25F90", appVersion: "0.1.0"),
        records: [
            .remote(.connected(.init(
                token: "safe-token",
                generation: .firstGeneration,
                transport: "GameController"
            ))),
            .device(timestampNanoseconds: 2, summary: .init(
                deviceToken: "hid-token",
                vendorID: 1452,
                productID: 1,
                isBuiltIn: false,
                transport: "Bluetooth"
            )),
            .remote(.touch(.init(timestampNanoseconds: 3, x: -0.5, y: 0.75, phase: .began))),
            .remote(.button(timestampNanoseconds: 4, button: .touchClick, isPressed: true)),
            .remote(.button(timestampNanoseconds: 5, button: .menu, isPressed: true)),
            .hidReport(timestampNanoseconds: 6, deviceToken: "hid-token", reportID: 2, bytes: Data([1])),
            .hidReport(timestampNanoseconds: 7, deviceToken: "hid-token", reportID: 1, bytes: Data([2])),
        ]
    )
    let digest = try CaptureDigest.sha256(document)

    let markdown = try ProbeReportRenderer.markdown(for: document)

    #expect(markdown == """
    # Siri Remote Hardware Report

    - GameController detected: Yes
    - CoreHID candidate detected: Yes
    - Touch observed: Yes
    - Motion observed: No
    - Battery observed: No
    - Captured buttons: menu, touchClick
    - HID report IDs: 1, 2
    - OS: macOS 26.5.1
    - OS build: 25F90
    - App version: 0.1.0
    - Remote events: 4
    - HID reports: 2
    - Touch X range: -0.500...-0.500
    - Touch Y range: 0.750...0.750
    - Warnings: None
    - Capture SHA-256: \(digest)
    """)
}

@Test func rendererNeverLeaksSuppliedSensitiveValues() throws {
    let secret = "/Users/alice AA:BB:CC:DD"
    let document = CaptureDocument(
        fileURL: URL(filePath: "/tmp/test.remocapture"),
        metadata: .init(osVersion: "macOS", osBuild: "build", appVersion: "1"),
        records: [.note(timestampNanoseconds: 1, value: secret)]
    )

    let markdown = try ProbeReportRenderer.markdown(
        for: document,
        sensitiveValues: [secret, "alice"]
    )

    #expect(!markdown.contains(secret))
    #expect(!markdown.contains("alice"))
}
