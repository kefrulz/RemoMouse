import Foundation
import Testing
@testable import RemoMouseDomain

@Test func redactorRemovesEverySensitiveValue() {
    let redactor = SensitiveValueRedactor(sensitiveValues: [
        "SERIAL-EXAMPLE",
        "AA:BB:CC:DD:EE:FF",
        "/Users/example",
    ])

    let output = redactor.redact(
        "SERIAL-EXAMPLE at AA:BB:CC:DD:EE:FF in /Users/example"
    )

    #expect(!output.contains("SERIAL-EXAMPLE"))
    #expect(!output.contains("AA:BB:CC:DD:EE:FF"))
    #expect(!output.contains("/Users/example"))
    #expect(output.components(separatedBy: "<redacted:").count == 4)
}

@Test func redactorUsesStableTwelveCharacterTokens() {
    let redactor = SensitiveValueRedactor(sensitiveValues: ["SERIAL-EXAMPLE"])

    #expect(redactor.redact("SERIAL-EXAMPLE") == "<redacted:6a3a26705be6>")
}

@Test func longerSensitiveValuesAreReplacedBeforePrefixes() {
    let redactor = SensitiveValueRedactor(sensitiveValues: [
        "/Users/example",
        "/Users/example/private",
    ])

    let output = redactor.redact("/Users/example/private")

    #expect(output == "<redacted:0dc13f7ff589>")
}
