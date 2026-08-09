import Foundation

public enum SiriRemoteHandedness: String, Codable, CaseIterable, Sendable {
    case right
    case left
}

public enum SiriRemoteSpeedPreset: String, Codable, CaseIterable, Sendable {
    case precise
    case balanced
    case fast

    public var profile: SiriRemoteErgonomicProfile {
        switch self {
        case .precise:
            SiriRemoteErgonomicProfile(pointerSpeed: 4.5, scrollSpeed: 5.0)
        case .balanced:
            .balanced
        case .fast:
            SiriRemoteErgonomicProfile(pointerSpeed: 10.0, scrollSpeed: 9.5)
        }
    }
}

public struct SiriRemoteErgonomicProfile: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var handedness: SiriRemoteHandedness
    public var pointerSpeed: Double
    public var scrollSpeed: Double
    public var railWidth: Double
    public var pointerDeadZone: Double
    public var dragThreshold: Double
    public var compressionInterval: TimeInterval
    public var momentumEnabled: Bool
    public var tapToClick: Bool

    public init(
        schemaVersion: Int = currentSchemaVersion,
        handedness: SiriRemoteHandedness = .right,
        pointerSpeed: Double = 7,
        scrollSpeed: Double = 7,
        railWidth: Double = 0.18,
        pointerDeadZone: Double = 0.00045,
        dragThreshold: Double = 0.032,
        compressionInterval: TimeInterval = 0.10,
        momentumEnabled: Bool = true,
        tapToClick: Bool = false
    ) {
        self.schemaVersion = schemaVersion
        self.handedness = handedness
        self.pointerSpeed = pointerSpeed
        self.scrollSpeed = scrollSpeed
        self.railWidth = railWidth
        self.pointerDeadZone = pointerDeadZone
        self.dragThreshold = dragThreshold
        self.compressionInterval = compressionInterval
        self.momentumEnabled = momentumEnabled
        self.tapToClick = tapToClick
    }

    public static let balanced = SiriRemoteErgonomicProfile()

    public func validated() -> Self {
        var result = self
        result.schemaVersion = Self.currentSchemaVersion
        result.pointerSpeed = Self.clamp(pointerSpeed, to: 2...14, fallback: 7)
        result.scrollSpeed = Self.clamp(scrollSpeed, to: 2...14, fallback: 7)
        result.railWidth = Self.clamp(railWidth, to: 0.14...0.24, fallback: 0.18)
        result.pointerDeadZone = Self.clamp(
            pointerDeadZone,
            to: 0.0002...0.0015,
            fallback: 0.00045
        )
        result.dragThreshold = Self.clamp(dragThreshold, to: 0.02...0.08, fallback: 0.032)
        result.compressionInterval = Self.clamp(
            compressionInterval,
            to: 0.06...0.16,
            fallback: 0.10
        )
        return result
    }

    public static func decodeOrDefault(_ data: Data) -> Self {
        guard let decoded = try? JSONDecoder().decode(Self.self, from: data),
              decoded.schemaVersion == currentSchemaVersion
        else { return .balanced }
        return decoded.validated()
    }

    private static func clamp(
        _ value: Double,
        to range: ClosedRange<Double>,
        fallback: Double
    ) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
