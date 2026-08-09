import IOKit.hid
@testable import RemoMouseHardware
import Testing

@Test func consumerControlMonitorDoesNotStarveGameControllerMotion() {
    #expect(SiriRemoteHIDMonitor.managerOpenOptions == IOOptionBits(kIOHIDOptionsTypeNone))
}

@Test func rawMotionFallbackTargetsFirstGenerationVendorSensorInterface() {
    let criteria = SiriRemoteMotionMonitor.matchingCriteria
    #expect(criteria[kIOHIDVendorIDKey] == 76)
    #expect(criteria[kIOHIDProductIDKey] == 621)
    #expect(criteria[kIOHIDPrimaryUsagePageKey] == 0xFF00)
    #expect(criteria[kIOHIDPrimaryUsageKey] == 0x10)
}
