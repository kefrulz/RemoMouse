import Foundation
import RemoMouseDomain

public struct SiriRemoteAirPointerDelta: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = SiriRemoteAirPointerDelta(x: 0, y: 0)
}

public struct SiriRemoteAirPointerFilter: Sendable {
    public private(set) var isCalibrated = false

    private let calibrationNanoseconds: UInt64
    private let staleNanoseconds: UInt64 = 100_000_000
    private var calibrationStartedAt: UInt64?
    private var calibrationHorizontal = 0.0
    private var calibrationVertical = 0.0
    private var calibrationCount = 0
    private var horizontalBias = 0.0
    private var verticalBias = 0.0
    private var smoothedHorizontal = 0.0
    private var smoothedVertical = 0.0
    private var lastTimestamp: UInt64?

    public init(calibrationDuration: TimeInterval = 0.5) {
        calibrationNanoseconds = UInt64(max(calibrationDuration, 0) * 1_000_000_000)
    }

    public mutating func update(
        _ sample: MotionSample,
        now: UInt64 = DispatchTime.now().uptimeNanoseconds
    ) -> SiriRemoteAirPointerDelta? {
        guard now <= sample.timestampNanoseconds
                || now - sample.timestampNanoseconds <= staleNanoseconds,
              abs(sample.rotationX) <= 20,
              abs(sample.rotationY) <= 20,
              abs(sample.rotationZ) <= 20
        else { return nil }

        let rates = projectedRates(sample)
        if !isCalibrated {
            let started = calibrationStartedAt ?? sample.timestampNanoseconds
            calibrationStartedAt = started
            calibrationHorizontal += rates.horizontal
            calibrationVertical += rates.vertical
            calibrationCount += 1
            guard sample.timestampNanoseconds - started >= calibrationNanoseconds else {
                lastTimestamp = sample.timestampNanoseconds
                return nil
            }
            horizontalBias = calibrationHorizontal / Double(calibrationCount)
            verticalBias = calibrationVertical / Double(calibrationCount)
            isCalibrated = true
            lastTimestamp = sample.timestampNanoseconds
            return .zero
        }

        guard let previousTimestamp = lastTimestamp,
              sample.timestampNanoseconds > previousTimestamp
        else {
            lastTimestamp = sample.timestampNanoseconds
            return .zero
        }
        lastTimestamp = sample.timestampNanoseconds
        let elapsed = min(Double(sample.timestampNanoseconds - previousTimestamp) / 1_000_000_000, 0.05)

        let horizontal = rates.horizontal - horizontalBias
        let vertical = rates.vertical - verticalBias
        let deadZone = 0.035
        if hypot(horizontal, vertical) < deadZone {
            smoothedHorizontal = 0
            smoothedVertical = 0
            horizontalBias += horizontal * 0.002
            verticalBias += vertical * 0.002
            return .zero
        }

        let magnitude = hypot(horizontal, vertical)
        let smoothing = min(max(0.30 + magnitude * 0.10, 0.30), 0.62)
        smoothedHorizontal += (horizontal - smoothedHorizontal) * smoothing
        smoothedVertical += (vertical - smoothedVertical) * smoothing
        let acceleration = 1 + min(max((magnitude - 0.10) * 0.65, 0), 2.2)
        let pointsPerRadian = 680.0
        return SiriRemoteAirPointerDelta(
            x: smoothedHorizontal * elapsed * pointsPerRadian * acceleration,
            y: -smoothedVertical * elapsed * pointsPerRadian * acceleration
        )
    }

    public mutating func reset() {
        self = SiriRemoteAirPointerFilter(
            calibrationDuration: Double(calibrationNanoseconds) / 1_000_000_000
        )
    }

    private func projectedRates(_ sample: MotionSample) -> (horizontal: Double, vertical: Double) {
        let gravityLength = max(hypot(sample.gravityX, hypot(sample.gravityY, sample.gravityZ)), 0.0001)
        let up = (
            x: -sample.gravityX / gravityLength,
            y: -sample.gravityY / gravityLength,
            z: -sample.gravityZ / gravityLength
        )
        let horizontal = sample.rotationX * up.x
            + sample.rotationY * up.y
            + sample.rotationZ * up.z

        // The top edge of a Siri Remote is its forward direction. Crossing it
        // with gravity yields a roll-independent pitch axis for wand aiming.
        var right = (x: up.z, y: 0.0, z: -up.x)
        let rightLength = hypot(right.x, right.z)
        if rightLength < 0.05 {
            right = (x: 1, y: 0, z: 0)
        } else {
            right = (x: right.x / rightLength, y: 0, z: right.z / rightLength)
        }
        let vertical = sample.rotationX * right.x
            + sample.rotationY * right.y
            + sample.rotationZ * right.z
        return (horizontal, vertical)
    }
}
