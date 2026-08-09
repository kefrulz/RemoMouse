import CMultitouchBridge
import Foundation

public struct SiriRemoteMultitouchSample: Equatable, Sendable {
    public let timestamp: TimeInterval
    public let x: Double
    public let y: Double
    public let velocityX: Double
    public let velocityY: Double
    public let pressure: Double
    public let majorAxis: Double
    public let minorAxis: Double
    public let density: Double
    public let state: UInt32
    public let touchCount: Int

    public init(
        timestamp: TimeInterval = 0,
        x: Double,
        y: Double,
        velocityX: Double = 0,
        velocityY: Double = 0,
        pressure: Double,
        majorAxis: Double = 0.06,
        minorAxis: Double = 0.04,
        density: Double = 0,
        state: UInt32,
        touchCount: Int
    ) {
        self.timestamp = timestamp
        self.x = x
        self.y = y
        self.velocityX = velocityX
        self.velocityY = velocityY
        self.pressure = pressure
        self.majorAxis = majorAxis
        self.minorAxis = minorAxis
        self.density = density
        self.state = state
        self.touchCount = touchCount
    }

    public var contactArea: Double { max(majorAxis * minorAxis, 0) }

    public var isContact: Bool {
        touchCount > 0 && state >= 3 && state <= 5
    }
}

public final class SiriRemoteMultitouchMonitor: @unchecked Sendable {
    public typealias Handler = @Sendable (SiriRemoteMultitouchSample) -> Void
    private let handler: Handler

    public init(handler: @escaping Handler) {
        self.handler = handler
    }

    @discardableResult
    public func start() -> Bool {
        RMStartRemoteTouch({ timestamp, x, y, velocityX, velocityY, pressure, majorAxis, minorAxis, density, state, touchCount, context in
            guard let context else { return }
            let monitor = Unmanaged<SiriRemoteMultitouchMonitor>
                .fromOpaque(context).takeUnretainedValue()
            monitor.handler(SiriRemoteMultitouchSample(
                timestamp: timestamp,
                x: Double(x),
                y: Double(y),
                velocityX: Double(velocityX),
                velocityY: Double(velocityY),
                pressure: Double(pressure),
                majorAxis: Double(majorAxis),
                minorAxis: Double(minorAxis),
                density: Double(density),
                state: state,
                touchCount: touchCount
            ))
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    @discardableResult
    public func restart() -> Bool {
        RMRestartRemoteTouch() || start()
    }

    public func restartAsync() async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                continuation.resume(returning: restart())
            }
        }
    }
}
