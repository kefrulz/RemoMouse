import RemoMouseDomain

public struct ControllerMotionVector: Equatable, Sendable {
    public var gravityX: Double
    public var gravityY: Double
    public var gravityZ: Double
    public var rotationX: Double
    public var rotationY: Double
    public var rotationZ: Double

    public init(
        gravityX: Double,
        gravityY: Double,
        gravityZ: Double,
        rotationX: Double,
        rotationY: Double,
        rotationZ: Double
    ) {
        self.gravityX = gravityX
        self.gravityY = gravityY
        self.gravityZ = gravityZ
        self.rotationX = rotationX
        self.rotationY = rotationY
        self.rotationZ = rotationZ
    }
}

public struct GameControllerSample: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var isTouching: Bool
    public var buttonA: Bool
    public var buttonX: Bool
    public var buttonMenu: Bool
    public var buttonHome: Bool
    public var motion: ControllerMotionVector?

    public init(
        x: Double = 0,
        y: Double = 0,
        isTouching: Bool = false,
        buttonA: Bool = false,
        buttonX: Bool = false,
        buttonMenu: Bool = false,
        buttonHome: Bool = false,
        motion: ControllerMotionVector? = nil
    ) {
        self.x = x
        self.y = y
        self.isTouching = isTouching
        self.buttonA = buttonA
        self.buttonX = buttonX
        self.buttonMenu = buttonMenu
        self.buttonHome = buttonHome
        self.motion = motion
    }

    public static let neutral = GameControllerSample()
}

public enum GameControllerEventMapper {
    public static func map(
        previous: GameControllerSample,
        current: GameControllerSample,
        timestampNanoseconds: UInt64
    ) -> [RemoteEvent] {
        var events: [RemoteEvent] = []

        if !previous.isTouching, current.isTouching {
            events.append(.touch(.init(
                timestampNanoseconds: timestampNanoseconds,
                x: clamp(current.x),
                y: clamp(current.y),
                phase: .began
            )))
        } else if previous.isTouching, current.isTouching,
                  previous.x != current.x || previous.y != current.y {
            events.append(.touch(.init(
                timestampNanoseconds: timestampNanoseconds,
                x: clamp(current.x),
                y: clamp(current.y),
                phase: .moved
            )))
        } else if previous.isTouching, !current.isTouching {
            events.append(.touch(.init(
                timestampNanoseconds: timestampNanoseconds,
                x: clamp(previous.x),
                y: clamp(previous.y),
                phase: .ended
            )))
        }

        appendButtonEdge(
            previous: previous.buttonA,
            current: current.buttonA,
            button: .touchClick,
            timestampNanoseconds: timestampNanoseconds,
            to: &events
        )
        appendButtonEdge(
            previous: previous.buttonX,
            current: current.buttonX,
            button: .playPause,
            timestampNanoseconds: timestampNanoseconds,
            to: &events
        )
        appendButtonEdge(
            previous: previous.buttonMenu,
            current: current.buttonMenu,
            button: .menu,
            timestampNanoseconds: timestampNanoseconds,
            to: &events
        )
        appendButtonEdge(
            previous: previous.buttonHome,
            current: current.buttonHome,
            button: .home,
            timestampNanoseconds: timestampNanoseconds,
            to: &events
        )

        if current.motion != previous.motion, let motion = current.motion {
            events.append(.motion(.init(
                timestampNanoseconds: timestampNanoseconds,
                gravityX: motion.gravityX,
                gravityY: motion.gravityY,
                gravityZ: motion.gravityZ,
                rotationX: motion.rotationX,
                rotationY: motion.rotationY,
                rotationZ: motion.rotationZ
            )))
        }

        return events
    }

    private static func appendButtonEdge(
        previous: Bool,
        current: Bool,
        button: RemoteButton,
        timestampNanoseconds: UInt64,
        to events: inout [RemoteEvent]
    ) {
        guard previous != current else { return }
        events.append(.button(
            timestampNanoseconds: timestampNanoseconds,
            button: button,
            isPressed: current
        ))
    }

    private static func clamp(_ value: Double) -> Double {
        min(1, max(-1, value))
    }
}
