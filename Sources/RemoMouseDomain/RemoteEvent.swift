public enum RemoteButton: String, Codable, CaseIterable, Equatable, Sendable {
    case touchClick
    case menu
    case home
    case playPause
    case volumeUp
    case volumeDown
    case siri
}

public enum TouchPhase: String, Codable, Equatable, Sendable {
    case began
    case moved
    case ended
}

public struct TouchSample: Codable, Equatable, Sendable {
    public let timestampNanoseconds: UInt64
    public let x: Double
    public let y: Double
    public let phase: TouchPhase

    public init(
        timestampNanoseconds: UInt64,
        x: Double,
        y: Double,
        phase: TouchPhase
    ) {
        self.timestampNanoseconds = timestampNanoseconds
        self.x = x
        self.y = y
        self.phase = phase
    }
}

public struct MotionSample: Codable, Equatable, Sendable {
    public let timestampNanoseconds: UInt64
    public let gravityX: Double
    public let gravityY: Double
    public let gravityZ: Double
    public let rotationX: Double
    public let rotationY: Double
    public let rotationZ: Double

    public init(
        timestampNanoseconds: UInt64,
        gravityX: Double,
        gravityY: Double,
        gravityZ: Double,
        rotationX: Double,
        rotationY: Double,
        rotationZ: Double
    ) {
        self.timestampNanoseconds = timestampNanoseconds
        self.gravityX = gravityX
        self.gravityY = gravityY
        self.gravityZ = gravityZ
        self.rotationX = rotationX
        self.rotationY = rotationY
        self.rotationZ = rotationZ
    }
}

public enum RemoteEvent: Codable, Equatable, Sendable {
    case connected(DeviceIdentity)
    case disconnected(reason: String)
    case touch(TouchSample)
    case button(timestampNanoseconds: UInt64, button: RemoteButton, isPressed: Bool)
    case motion(MotionSample)
    case battery(timestampNanoseconds: UInt64, percentage: Int)
}
