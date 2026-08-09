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

    public init() {}

    public mutating func update(dx: Double, dy: Double, scale: Double) -> SiriRemotePixelDelta {
        guard hypot(dx, dy) >= 0.0008 else { return .zero }

        if axis == .undecided {
            if abs(dy) > abs(dx) * 1.5 {
                axis = .vertical
            } else if abs(dx) > abs(dy) * 1.5 {
                axis = .horizontal
            } else {
                axis = .free
            }
        }

        let filteredX = axis == .vertical ? 0 : dx
        let filteredY = axis == .horizontal ? 0 : dy
        let smoothing = 0.32
        smoothedX += (filteredX - smoothedX) * smoothing
        smoothedY += (filteredY - smoothedY) * smoothing
        residualX += smoothedX * scale
        residualY += smoothedY * scale

        let pixelsX = Int32(residualX)
        let pixelsY = Int32(residualY)
        residualX -= Double(pixelsX)
        residualY -= Double(pixelsY)
        return SiriRemotePixelDelta(x: pixelsX, y: pixelsY)
    }

    public mutating func reset() {
        self = SiriRemoteScrollFilter()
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
