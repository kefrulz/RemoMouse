import Foundation

public struct SiriRemotePixelDelta: Equatable, Sendable {
    public var x: Int32
    public var y: Int32

    public init(x: Int32, y: Int32) {
        self.x = x
        self.y = y
    }

    public static let zero = SiriRemotePixelDelta(x: 0, y: 0)

    public static func += (left: inout Self, right: Self) {
        left.x += right.x
        left.y += right.y
    }
}

public struct SiriRemoteScrollFilter: Sendable {
    private enum Axis: Sendable { case undecided, horizontal, vertical, free }

    private var axis = Axis.undecided
    private var smoothedX = 0.0
    private var smoothedY = 0.0
    private var residualX = 0.0
    private var residualY = 0.0
    private var velocityX = 0.0
    private var velocityY = 0.0
    private var lastTimestamp: TimeInterval?
    private var lastMeaningfulTimestamp: TimeInterval?

    public init() {}

    public mutating func update(
        dx: Double,
        dy: Double,
        contactArea: Double = 0.006,
        scale: Double,
        timestamp: TimeInterval? = nil
    ) -> SiriRemotePixelDelta {
        let areaFactor = min(max((contactArea - 0.002) / 0.010, 0), 1)
        let jitterThreshold = 0.00055 + areaFactor * 0.00055
        guard hypot(dx, dy) >= jitterThreshold else { return .zero }

        if axis == .undecided {
            if abs(dy) > abs(dx) * 1.5 {
                axis = .vertical
            } else if abs(dx) > abs(dy) * 1.5 {
                axis = .horizontal
            } else {
                axis = .free
            }
        }

        let magnitude = hypot(dx, dy)
        let acceleration = 1 + min(max((magnitude - 0.003) * 40, 0), 1.8)
        let filteredX = axis == .vertical ? 0 : dx * acceleration
        let filteredY = axis == .horizontal ? 0 : dy * acceleration
        let smoothing = 0.38 - areaFactor * 0.10
        smoothedX += (filteredX - smoothedX) * smoothing
        smoothedY += (filteredY - smoothedY) * smoothing
        let pixelsX = smoothedX * scale
        let pixelsY = smoothedY * scale
        residualX += pixelsX
        residualY += pixelsY

        if let timestamp {
            if let lastTimestamp {
                let interval = timestamp - lastTimestamp
                if interval > 0, interval <= 0.1, hypot(pixelsX, pixelsY) >= 0.25 {
                    let velocitySmoothing = 0.35
                    velocityX += (pixelsX / interval - velocityX) * velocitySmoothing
                    velocityY += (pixelsY / interval - velocityY) * velocitySmoothing
                    lastMeaningfulTimestamp = timestamp
                }
            }
            lastTimestamp = timestamp
        }

        let emittedX = Int32(residualX)
        let emittedY = Int32(residualY)
        residualX -= Double(emittedX)
        residualY -= Double(emittedY)
        return SiriRemotePixelDelta(x: emittedX, y: emittedY)
    }

    public func end(timestamp: TimeInterval) -> SiriRemoteScrollMomentum? {
        guard let lastMeaningfulTimestamp,
              timestamp - lastMeaningfulTimestamp <= 0.08,
              hypot(velocityX, velocityY) >= 35
        else { return nil }
        return SiriRemoteScrollMomentum(velocityX: velocityX, velocityY: velocityY)
    }

    public mutating func reset() {
        self = SiriRemoteScrollFilter()
    }
}

public struct SiriRemoteScrollMomentum: Sendable {
    private var velocityX: Double
    private var velocityY: Double
    private var residualX = 0.0
    private var residualY = 0.0
    private var duration = 0.0
    private var isFinished = false

    init(velocityX: Double, velocityY: Double) {
        self.velocityX = velocityX
        self.velocityY = velocityY
    }

    public mutating func step(elapsed: TimeInterval) -> SiriRemotePixelDelta? {
        guard !isFinished, elapsed > 0 else { return nil }
        duration += elapsed
        guard duration <= 0.65, hypot(velocityX, velocityY) >= 4 else {
            isFinished = true
            return nil
        }

        residualX += velocityX * elapsed
        residualY += velocityY * elapsed
        let decay = exp(-8 * elapsed)
        velocityX *= decay
        velocityY *= decay

        let emittedX = Int32(residualX)
        let emittedY = Int32(residualY)
        residualX -= Double(emittedX)
        residualY -= Double(emittedY)
        return SiriRemotePixelDelta(x: emittedX, y: emittedY)
    }
}

public struct SiriRemoteClickGuard: Sendable {
    private let stabilizationInterval: TimeInterval
    private var suppressUntil: TimeInterval?

    public init(stabilizationInterval: TimeInterval = 0.12) {
        self.stabilizationInterval = stabilizationInterval
    }

    public mutating func setPressed(_ pressed: Bool, timestamp: TimeInterval) {
        suppressUntil = pressed ? timestamp + stabilizationInterval : nil
    }

    public func suppressesMotion(timestamp: TimeInterval) -> Bool {
        guard let suppressUntil else { return false }
        return timestamp < suppressUntil
    }
}
