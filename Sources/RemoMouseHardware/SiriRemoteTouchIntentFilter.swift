import Foundation

public enum SiriRemoteTouchIntent: Equatable, Sendable {
    case pending
    case pointer
    case verticalScroll
    case ended
}

public struct SiriRemoteTouchIntentFilter: Sendable {
    private enum Lock: Sendable { case undecided, pointer, scroll }

    private let edgeWidth: Double
    private let activationDistance: Double
    private var origin: (x: Double, y: Double)?
    private var isEdgeEligible = false
    private var lock = Lock.undecided

    public init(edgeWidth: Double = 0.18, activationDistance: Double = 0.024) {
        self.edgeWidth = edgeWidth
        self.activationDistance = activationDistance
    }

    public mutating func update(x: Double, y: Double, isContact: Bool) -> SiriRemoteTouchIntent {
        guard isContact else {
            reset()
            return .ended
        }
        guard let origin else {
            self.origin = (x, y)
            isEdgeEligible = x >= 1 - edgeWidth
            return isEdgeEligible ? .pending : .pointer
        }

        switch lock {
        case .pointer: return .pointer
        case .scroll: return .verticalScroll
        case .undecided: break
        }

        guard isEdgeEligible else {
            lock = .pointer
            return .pointer
        }
        let dx = x - origin.x
        let dy = y - origin.y
        if abs(dy) >= activationDistance, abs(dy) >= abs(dx) * 1.5 {
            lock = .scroll
            return .verticalScroll
        }
        if abs(dx) >= activationDistance, abs(dx) > abs(dy) * 1.5 {
            lock = .pointer
            return .pointer
        }
        if hypot(dx, dy) >= activationDistance * 2 {
            lock = .pointer
            return .pointer
        }
        return .pending
    }

    public mutating func reset() {
        origin = nil
        isEdgeEligible = false
        lock = .undecided
    }
}
