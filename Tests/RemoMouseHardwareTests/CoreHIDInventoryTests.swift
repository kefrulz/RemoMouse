import Foundation
import RemoMouseHardware
import Testing

@Test func candidateRequiresExternalAppleDevice() {
    #expect(HIDDeviceSummary(vendorID: 1452, productID: 1, isBuiltIn: false).isRemoteCandidate)
    #expect(HIDDeviceSummary(vendorID: 76, productID: 621, isBuiltIn: false).isRemoteCandidate)
    #expect(!HIDDeviceSummary(vendorID: 1452, productID: 1, isBuiltIn: true).isRemoteCandidate)
    #expect(!HIDDeviceSummary(vendorID: 0, productID: 1, isBuiltIn: false).isRemoteCandidate)
}

@Test func summarySanitizesIdentityAndNormalizesMetadata() throws {
    let summary = HIDDeviceSummary(
        deviceToken: "<redacted:abcdef123456>",
        vendorID: 1452,
        productID: 999,
        isBuiltIn: false,
        transport: "Bluetooth",
        product: "Remote",
        manufacturerToken: "<redacted:654321fedcba>",
        descriptorByteCount: 128,
        reportIDs: [7, 1, 7, 3]
    )

    #expect(summary.reportIDs == [1, 3, 7])
    #expect(summary.transport == "Bluetooth")
    #expect(summary.descriptorByteCount == 128)

    let encoded = try JSONEncoder().encode(summary)
    let json = String(decoding: encoded, as: UTF8.self)
    #expect(!json.localizedCaseInsensitiveContains("serial"))
    #expect(!json.localizedCaseInsensitiveContains("uniqueID"))
}

@Test func captureBudgetStopsAtEitherLimitAndWarnsOnce() {
    var budget = HIDCaptureBudget(maxReports: 2, maxBytes: 4)

    #expect(budget.record(byteCount: 2) == .accepted)
    #expect(budget.record(byteCount: 2) == .accepted)
    #expect(budget.record(byteCount: 1) == .limitReached)
    #expect(budget.record(byteCount: 1) == .ignored)
    #expect(budget.reportCount == 2)
    #expect(budget.byteCount == 4)
}
