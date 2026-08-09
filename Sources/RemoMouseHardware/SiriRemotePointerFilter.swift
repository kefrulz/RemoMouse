import Foundation

public struct SiriRemoteContinuousDelta: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = SiriRemoteContinuousDelta(x: 0, y: 0)
}

public struct SiriRemotePointerFilter: Sendable {
    private var lastTimestamp: TimeInterval?
    private var smoothedX = 0.0
    private var smoothedY = 0.0
    private var previousInputX = 0.0
    private var previousInputY = 0.0

    public init() {}

    public mutating func update(
        dx: Double,
        dy: Double,
        velocityX: Double = 0,
        velocityY: Double = 0,
        contactArea: Double = 0.006,
        timestamp: TimeInterval,
        profile: SiriRemoteErgonomicProfile
    ) -> SiriRemoteContinuousDelta {
        guard dx.isFinite, dy.isFinite, velocityX.isFinite, velocityY.isFinite,
              contactArea.isFinite, timestamp.isFinite
        else {
            reset()
            return .zero
        }

        guard let priorTimestamp = lastTimestamp else {
            lastTimestamp = timestamp
            return .zero
        }
        let elapsed = timestamp - priorTimestamp
        lastTimestamp = timestamp
        guard elapsed > 0, elapsed <= 0.10 else {
            smoothedX = 0
            smoothedY = 0
            previousInputX = 0
            previousInputY = 0
            return .zero
        }

        let safeProfile = profile.validated()
        let areaFactor = min(max((contactArea - 0.002) / 0.010, 0), 1)
        let deadZone = safeProfile.pointerDeadZone * (0.90 + areaFactor * 0.75)
        let distance = hypot(dx, dy)
        guard distance >= deadZone else {
            previousInputX = dx
            previousInputY = dy
            return .zero
        }

        if dx * previousInputX < 0 { smoothedX = 0 }
        if dy * previousInputY < 0 { smoothedY = 0 }
        previousInputX = dx
        previousInputY = dy

        let measuredVelocity = min(distance / elapsed, 4)
        let hardwareVelocity = min(hypot(velocityX, velocityY), 4)
        let velocity = max(measuredVelocity, hardwareVelocity)
        let acceleration = 0.88 + min(velocity * 0.72, 2.15)
        let smoothing = min(max(0.30 + velocity * 0.15 - areaFactor * 0.07, 0.24), 0.80)
        smoothedX += (dx - smoothedX) * smoothing
        smoothedY += (dy - smoothedY) * smoothing

        let scale = safeProfile.pointerSpeed * 14.5 * acceleration
        return SiriRemoteContinuousDelta(
            x: smoothedX * scale,
            y: smoothedY * scale
        )
    }

    public mutating func reset() {
        self = SiriRemotePointerFilter()
    }
}
