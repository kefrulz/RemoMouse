public enum ObservedCapability: String, Codable, CaseIterable, Hashable, Sendable {
    case touch
    case motion
    case battery
    case gameController
    case coreHID
}

public struct ProbeState: Equatable, Sendable {
    public enum Phase: String, Equatable, Sendable {
        case idle
        case discovering
        case capturing
        case complete
        case failed
    }

    public var phase: Phase
    public var observed: Set<ObservedCapability>
    public var failureMessage: String?

    public init(
        phase: Phase,
        observed: Set<ObservedCapability> = [],
        failureMessage: String? = nil
    ) {
        self.phase = phase
        self.observed = observed
        self.failureMessage = failureMessage
    }

    public static let idle = ProbeState(phase: .idle)
}

public enum ProbeAction: Equatable, Sendable {
    case started
    case gameControllerConnected
    case coreHIDConnected
    case eventObserved(ObservedCapability)
    case captureStopped
    case failed(String)
    case retry
}

public enum ProbeStateReducer {
    public static func reduce(_ state: ProbeState, _ action: ProbeAction) -> ProbeState {
        switch action {
        case .started, .retry:
            return ProbeState(phase: .discovering)
        case .gameControllerConnected:
            return observing(.gameController, in: state)
        case .coreHIDConnected:
            return observing(.coreHID, in: state)
        case let .eventObserved(capability):
            return observing(capability, in: state)
        case .captureStopped:
            guard state.phase != .failed else { return state }
            var result = state
            result.phase = .complete
            return result
        case let .failed(message):
            var result = state
            result.phase = .failed
            result.failureMessage = message
            return result
        }
    }

    private static func observing(
        _ capability: ObservedCapability,
        in state: ProbeState
    ) -> ProbeState {
        var result = state
        result.observed.insert(capability)
        result.failureMessage = nil
        if result.phase == .discovering {
            result.phase = .capturing
        }
        return result
    }
}
