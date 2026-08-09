public enum SiriRemoteCommand: Equatable, Sendable {
    case toggleMode
    case toggleEnabled
    case adjustSpeed(Double)
    case missionControl
}

public struct SiriRemoteButtonInterpreter: Sendable {
    private var previousMask: UInt8 = 0

    public init() {}

    public mutating func commands(for mask: UInt8) -> [SiriRemoteCommand] {
        let pressed = mask & ~previousMask
        previousMask = mask
        var commands: [SiriRemoteCommand] = []
        if pressed & 0x08 != 0 { commands.append(.toggleMode) }
        if pressed & 0x10 != 0 { commands.append(.toggleEnabled) }
        if pressed & 0x02 != 0 { commands.append(.adjustSpeed(1)) }
        if pressed & 0x04 != 0 { commands.append(.adjustSpeed(-1)) }
        if pressed & 0x01 != 0 { commands.append(.missionControl) }
        return commands
    }
}
