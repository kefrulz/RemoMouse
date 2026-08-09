import Testing
@testable import RemoMouseDomain
@testable import RemoMouseHardware

@Test func mapperEmitsOnlyChangedButtonEdges() {
    let previous = GameControllerSample.neutral
    var current = previous
    current.buttonA = true

    let events = GameControllerEventMapper.map(
        previous: previous,
        current: current,
        timestampNanoseconds: 10
    )

    #expect(events == [
        .button(timestampNanoseconds: 10, button: .touchClick, isPressed: true),
    ])
    #expect(GameControllerEventMapper.map(
        previous: current,
        current: current,
        timestampNanoseconds: 11
    ).isEmpty)
}

@Test func mapperClampsTouchAndTracksContactPhases() {
    let began = GameControllerSample(x: 1.4, y: -1.3, isTouching: true)
    let moved = GameControllerSample(x: 0.5, y: 0.25, isTouching: true)
    let ended = GameControllerSample(x: 0, y: 0, isTouching: false)

    #expect(GameControllerEventMapper.map(
        previous: .neutral,
        current: began,
        timestampNanoseconds: 1
    ) == [.touch(.init(timestampNanoseconds: 1, x: 1, y: -1, phase: .began))])

    #expect(GameControllerEventMapper.map(
        previous: began,
        current: moved,
        timestampNanoseconds: 2
    ) == [.touch(.init(timestampNanoseconds: 2, x: 0.5, y: 0.25, phase: .moved))])

    #expect(GameControllerEventMapper.map(
        previous: moved,
        current: ended,
        timestampNanoseconds: 3
    ) == [.touch(.init(timestampNanoseconds: 3, x: 0.5, y: 0.25, phase: .ended))])
}

@Test func mapperMapsSecondaryButtonsAndMotion() {
    var current = GameControllerSample.neutral
    current.buttonX = true
    current.buttonMenu = true
    current.buttonHome = true
    current.motion = .init(
        gravityX: 0.1,
        gravityY: 0.2,
        gravityZ: 0.3,
        rotationX: 1.1,
        rotationY: 1.2,
        rotationZ: 1.3
    )

    #expect(GameControllerEventMapper.map(
        previous: .neutral,
        current: current,
        timestampNanoseconds: 9
    ) == [
        .button(timestampNanoseconds: 9, button: .playPause, isPressed: true),
        .button(timestampNanoseconds: 9, button: .menu, isPressed: true),
        .button(timestampNanoseconds: 9, button: .home, isPressed: true),
        .motion(.init(
            timestampNanoseconds: 9,
            gravityX: 0.1,
            gravityY: 0.2,
            gravityZ: 0.3,
            rotationX: 1.1,
            rotationY: 1.2,
            rotationZ: 1.3
        )),
    ])
}
