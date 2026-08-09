import Foundation

public enum SiriRemoteTouchSessionState: Equatable, Sendable {
    case resting
    case aiming
    case scrollPending
    case scrolling
    case pressed
    case dragging
    case ended
}

public enum SiriRemoteScrollPhase: Equatable, Sendable {
    case began
    case changed
    case ended
}

public enum SiriRemoteTouchSessionAction: Sendable {
    case pointer(SiriRemoteContinuousDelta)
    case scroll(SiriRemotePixelDelta, SiriRemoteScrollPhase)
    case dragBegan
    case drag(SiriRemoteContinuousDelta)
    case tap
    case ended(momentum: SiriRemoteScrollMomentum?)
}

public struct SiriRemoteTouchSessionInterpreter: Sendable {
    public private(set) var state = SiriRemoteTouchSessionState.resting

    private var origin: (x: Double, y: Double)?
    private var lastSample: SiriRemoteMultitouchSample?
    private var contactStartedAt: TimeInterval?
    private var pressStartedAt: TimeInterval?
    private var pressOrigin: (x: Double, y: Double)?
    private var physicalWasPressed = false
    private var hadPhysicalPress = false
    private var maximumTravel = 0.0
    private var scrollOutputActive = false
    private var pointerFilter = SiriRemotePointerFilter()
    private var scrollFilter = SiriRemoteScrollFilter()

    public init() {}

    public mutating func update(
        sample: SiriRemoteMultitouchSample,
        physicalPressed: Bool,
        profile: SiriRemoteErgonomicProfile,
        forceScroll: Bool = false
    ) -> [SiriRemoteTouchSessionAction] {
        let safeProfile = profile.validated()
        guard sample.isContact else {
            return finish(timestamp: sample.timestamp, profile: safeProfile)
        }

        guard let prior = lastSample, let origin else {
            return begin(
                sample: sample,
                physicalPressed: physicalPressed,
                profile: safeProfile,
                forceScroll: forceScroll
            )
        }

        let dx = sample.x - prior.x
        let dy = sample.y - prior.y
        let totalX = sample.x - origin.x
        let totalY = sample.y - origin.y
        maximumTravel = max(maximumTravel, hypot(totalX, totalY))
        lastSample = sample

        if physicalPressed, !physicalWasPressed {
            physicalWasPressed = true
            hadPhysicalPress = true
            pressStartedAt = sample.timestamp
            pressOrigin = (sample.x, sample.y)
            pointerFilter.reset()
            _ = pointerFilter.update(
                dx: 0,
                dy: 0,
                contactArea: sample.contactArea,
                timestamp: sample.timestamp,
                profile: safeProfile
            )
            var actions: [SiriRemoteTouchSessionAction] = []
            if state == .scrolling, scrollOutputActive {
                actions.append(.scroll(.zero, .ended))
            }
            scrollOutputActive = false
            scrollFilter.reset()
            state = .pressed
            return actions
        }

        if !physicalPressed, physicalWasPressed {
            physicalWasPressed = false
            pressStartedAt = nil
            pressOrigin = nil
            pointerFilter.reset()
            _ = pointerFilter.update(
                dx: 0,
                dy: 0,
                contactArea: sample.contactArea,
                timestamp: sample.timestamp,
                profile: safeProfile
            )
            state = forceScroll ? .scrolling : .aiming
            return []
        }

        switch state {
        case .resting, .ended:
            return begin(
                sample: sample,
                physicalPressed: physicalPressed,
                profile: safeProfile,
                forceScroll: forceScroll
            )
        case .scrollPending:
            return resolvePending(
                sample: sample,
                dx: dx,
                dy: dy,
                totalX: totalX,
                totalY: totalY,
                profile: safeProfile
            )
        case .aiming:
            let delta = pointerFilter.update(
                dx: dx,
                dy: dy,
                velocityX: sample.velocityX,
                velocityY: sample.velocityY,
                contactArea: sample.contactArea,
                timestamp: sample.timestamp,
                profile: safeProfile
            )
            return delta == .zero ? [] : [.pointer(delta)]
        case .scrolling:
            return updateScroll(sample: sample, dx: dx, dy: dy, profile: safeProfile)
        case .pressed:
            guard physicalPressed, let pressStartedAt, let pressOrigin else { return [] }
            let pressTravel = hypot(sample.x - pressOrigin.x, sample.y - pressOrigin.y)
            guard sample.timestamp - pressStartedAt >= safeProfile.compressionInterval,
                  pressTravel >= safeProfile.dragThreshold
            else { return [] }
            state = .dragging
            pointerFilter.reset()
            _ = pointerFilter.update(
                dx: 0,
                dy: 0,
                contactArea: sample.contactArea,
                timestamp: sample.timestamp,
                profile: safeProfile
            )
            return [.dragBegan]
        case .dragging:
            guard physicalPressed else { return [] }
            let delta = pointerFilter.update(
                dx: dx,
                dy: dy,
                velocityX: sample.velocityX,
                velocityY: sample.velocityY,
                contactArea: sample.contactArea,
                timestamp: sample.timestamp,
                profile: safeProfile
            )
            return delta == .zero ? [] : [.drag(delta)]
        }
    }

    public mutating func cancel() -> [SiriRemoteTouchSessionAction] {
        var actions: [SiriRemoteTouchSessionAction] = []
        if state == .scrolling, scrollOutputActive {
            actions.append(.scroll(.zero, .ended))
        }
        actions.append(.ended(momentum: nil))
        reset(to: .ended)
        return actions
    }

    private mutating func begin(
        sample: SiriRemoteMultitouchSample,
        physicalPressed: Bool,
        profile: SiriRemoteErgonomicProfile,
        forceScroll: Bool
    ) -> [SiriRemoteTouchSessionAction] {
        origin = (sample.x, sample.y)
        lastSample = sample
        contactStartedAt = sample.timestamp
        physicalWasPressed = physicalPressed
        hadPhysicalPress = physicalPressed
        maximumTravel = 0
        pointerFilter.reset()
        scrollFilter.reset()
        scrollOutputActive = false

        if physicalPressed {
            state = .pressed
            pressStartedAt = sample.timestamp
            pressOrigin = (sample.x, sample.y)
        } else if forceScroll {
            state = .scrolling
        } else {
            let onRail = profile.handedness == .right
                ? sample.x >= 1 - profile.railWidth
                : sample.x <= profile.railWidth
            state = onRail ? .scrollPending : .aiming
        }

        _ = pointerFilter.update(
            dx: 0,
            dy: 0,
            contactArea: sample.contactArea,
            timestamp: sample.timestamp,
            profile: profile
        )
        return []
    }

    private mutating func resolvePending(
        sample: SiriRemoteMultitouchSample,
        dx: Double,
        dy: Double,
        totalX: Double,
        totalY: Double,
        profile: SiriRemoteErgonomicProfile
    ) -> [SiriRemoteTouchSessionAction] {
        let activationDistance = 0.024
        if abs(totalY) >= activationDistance, abs(totalY) >= abs(totalX) * 1.5 {
            state = .scrolling
            return updateScroll(sample: sample, dx: dx, dy: dy, profile: profile)
        }

        let inward = profile.handedness == .right ? totalX < 0 : totalX > 0
        let horizontalIntent = abs(totalX) >= activationDistance && abs(totalX) > abs(totalY) * 1.5
        if (inward && abs(totalX) >= activationDistance) || horizontalIntent || hypot(totalX, totalY) >= 0.048 {
            state = .aiming
            pointerFilter.reset()
            _ = pointerFilter.update(
                dx: 0,
                dy: 0,
                contactArea: sample.contactArea,
                timestamp: sample.timestamp,
                profile: profile
            )
        }
        return []
    }

    private mutating func updateScroll(
        sample: SiriRemoteMultitouchSample,
        dx: Double,
        dy: Double,
        profile: SiriRemoteErgonomicProfile
    ) -> [SiriRemoteTouchSessionAction] {
        let pixels = scrollFilter.update(
            dx: dx,
            dy: dy,
            contactArea: sample.contactArea,
            scale: profile.scrollSpeed * 28,
            timestamp: sample.timestamp
        )
        guard pixels != .zero else { return [] }
        let phase: SiriRemoteScrollPhase = scrollOutputActive ? .changed : .began
        scrollOutputActive = true
        return [.scroll(pixels, phase)]
    }

    private mutating func finish(
        timestamp: TimeInterval,
        profile: SiriRemoteErgonomicProfile
    ) -> [SiriRemoteTouchSessionAction] {
        guard state != .resting, state != .ended else { return [] }
        var actions: [SiriRemoteTouchSessionAction] = []
        var momentum: SiriRemoteScrollMomentum?
        if state == .scrolling, scrollOutputActive {
            actions.append(.scroll(.zero, .ended))
            if profile.momentumEnabled {
                momentum = scrollFilter.end(timestamp: timestamp)
            }
        } else if profile.tapToClick,
                  !hadPhysicalPress,
                  state == .aiming,
                  let contactStartedAt,
                  timestamp - contactStartedAt <= 0.22,
                  maximumTravel <= 0.012 {
            actions.append(.tap)
        }
        actions.append(.ended(momentum: momentum))
        reset(to: .ended)
        return actions
    }

    private mutating func reset(to newState: SiriRemoteTouchSessionState) {
        state = newState
        origin = nil
        lastSample = nil
        contactStartedAt = nil
        pressStartedAt = nil
        pressOrigin = nil
        physicalWasPressed = false
        hadPhysicalPress = false
        maximumTravel = 0
        scrollOutputActive = false
        pointerFilter.reset()
        scrollFilter.reset()
    }
}
