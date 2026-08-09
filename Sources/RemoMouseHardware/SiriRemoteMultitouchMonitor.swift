import CMultitouchBridge
import Foundation

public struct SiriRemoteMultitouchSample: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let pressure: Double
    public let state: UInt32
    public let touchCount: Int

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
        RMStartRemoteTouch({ x, y, pressure, state, touchCount, context in
            guard let context else { return }
            let monitor = Unmanaged<SiriRemoteMultitouchMonitor>
                .fromOpaque(context).takeUnretainedValue()
            monitor.handler(SiriRemoteMultitouchSample(
                x: Double(x),
                y: Double(y),
                pressure: Double(pressure),
                state: state,
                touchCount: touchCount
            ))
        }, Unmanaged.passUnretained(self).toOpaque())
    }
}
