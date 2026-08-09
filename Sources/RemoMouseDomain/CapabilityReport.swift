public struct CapabilityReport: Codable, Equatable, Sendable {
    public let device: DeviceIdentity?
    public let transport: String
    public let observedButtons: [RemoteButton]
    public let hasTouch: Bool
    public let hasMotion: Bool
    public let hasBattery: Bool
    public let reportIDs: [UInt32]
    public let warnings: [String]

    public init(
        device: DeviceIdentity?,
        transport: String,
        observedButtons: [RemoteButton],
        hasTouch: Bool,
        hasMotion: Bool,
        hasBattery: Bool,
        reportIDs: [UInt32],
        warnings: [String]
    ) {
        self.device = device
        self.transport = transport
        self.observedButtons = Array(Set(observedButtons)).sorted { $0.rawValue < $1.rawValue }
        self.hasTouch = hasTouch
        self.hasMotion = hasMotion
        self.hasBattery = hasBattery
        self.reportIDs = Array(Set(reportIDs)).sorted()
        self.warnings = Array(Set(warnings)).sorted()
    }
}
