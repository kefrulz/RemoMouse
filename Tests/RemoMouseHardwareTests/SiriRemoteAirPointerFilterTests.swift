import RemoMouseDomain
import Testing
@testable import RemoMouseHardware

private func motion(
    time: UInt64,
    gravity: (Double, Double, Double) = (0, 0, -1),
    rotation: (Double, Double, Double)
) -> MotionSample {
    MotionSample(
        timestampNanoseconds: time,
        gravityX: gravity.0,
        gravityY: gravity.1,
        gravityZ: gravity.2,
        rotationX: rotation.0,
        rotationY: rotation.1,
        rotationZ: rotation.2
    )
}

@Test func airPointerCalibratesBeforeEmittingMotion() {
    var filter = SiriRemoteAirPointerFilter(calibrationDuration: 0.5)

    #expect(filter.update(motion(time: 0, rotation: (0.01, 0, -0.01)), now: 0) == nil)
    #expect(filter.update(motion(time: 250_000_000, rotation: (0.01, 0, -0.01)), now: 250_000_000) == nil)
    #expect(filter.update(motion(time: 500_000_000, rotation: (0.01, 0, -0.01)), now: 500_000_000) == .zero)
    #expect(filter.isCalibrated)
}

@Test func airPointerMapsYawAndPitchWithoutIdleDrift() {
    var filter = SiriRemoteAirPointerFilter(calibrationDuration: 0)
    _ = filter.update(motion(time: 0, rotation: (0, 0, 0)), now: 0)

    let yaw = filter.update(
        motion(time: 16_000_000, rotation: (0, 0, 0.7)),
        now: 16_000_000
    )
    let pitch = filter.update(
        motion(time: 32_000_000, rotation: (0.7, 0, 0)),
        now: 32_000_000
    )

    #expect((yaw?.x ?? 0) != 0)
    #expect(abs(yaw?.y ?? 0) < abs(yaw?.x ?? 0))
    #expect((pitch?.y ?? 0) != 0)
    #expect(abs(pitch?.x ?? 0) < abs(pitch?.y ?? 0))

    for index in 3...30 {
        #expect(filter.update(
            motion(time: UInt64(index) * 16_000_000, rotation: (0, 0, 0)),
            now: UInt64(index) * 16_000_000
        ) == .zero)
    }
}

@Test func airPointerRejectsStaleAndImplausibleSamples() {
    var filter = SiriRemoteAirPointerFilter(calibrationDuration: 0)
    _ = filter.update(motion(time: 0, rotation: (0, 0, 0)), now: 0)

    #expect(filter.update(
        motion(time: 10_000_000, rotation: (0, 0, 0.8)),
        now: 200_000_000
    ) == nil)
    #expect(filter.update(
        motion(time: 210_000_000, rotation: (0, 0, 30)),
        now: 210_000_000
    ) == nil)
}

@Test func airPointerUsesGravityToRemainStableWhenRemoteRolls() {
    var flat = SiriRemoteAirPointerFilter(calibrationDuration: 0)
    var rolled = SiriRemoteAirPointerFilter(calibrationDuration: 0)
    _ = flat.update(motion(time: 0, gravity: (0, 0, -1), rotation: (0, 0, 0)), now: 0)
    _ = rolled.update(motion(time: 0, gravity: (-1, 0, 0), rotation: (0, 0, 0)), now: 0)

    let flatYaw = flat.update(
        motion(time: 16_000_000, gravity: (0, 0, -1), rotation: (0, 0, 0.7)),
        now: 16_000_000
    )
    let rolledYaw = rolled.update(
        motion(time: 16_000_000, gravity: (-1, 0, 0), rotation: (0.7, 0, 0)),
        now: 16_000_000
    )

    #expect(abs(flatYaw?.x ?? 0) > 0)
    #expect(abs(rolledYaw?.x ?? 0) > 0)
    #expect((flatYaw?.x ?? 0).sign == (rolledYaw?.x ?? 0).sign)
}
