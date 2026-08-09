import Foundation

public struct SiriRemoteClickSequence: Sendable {
    private let interval: TimeInterval
    private let maximumDistance: Double
    private var lastRelease: (timestamp: TimeInterval, x: Double, y: Double)?
    private var currentCount = 1

    public init(interval: TimeInterval, maximumDistance: Double) {
        self.interval = interval
        self.maximumDistance = maximumDistance
    }

    public mutating func press(timestamp: TimeInterval, x: Double, y: Double) -> Int {
        if let lastRelease,
           timestamp - lastRelease.timestamp <= interval,
           hypot(x - lastRelease.x, y - lastRelease.y) <= maximumDistance {
            currentCount = min(currentCount + 1, 3)
        } else {
            currentCount = 1
        }
        return currentCount
    }

    public mutating func release(timestamp: TimeInterval, x: Double, y: Double) -> Int {
        lastRelease = (timestamp, x, y)
        return currentCount
    }

    public mutating func reset() {
        lastRelease = nil
        currentCount = 1
    }
}

public enum SiriRemotePointerMotion: Equatable, Sendable {
    case moved
    case leftDragged
    case rightDragged

    public init(buttonMask: UInt8) {
        if buttonMask & 0x80 != 0 {
            self = .leftDragged
        } else if buttonMask & 0x20 != 0 {
            self = .rightDragged
        } else {
            self = .moved
        }
    }
}
