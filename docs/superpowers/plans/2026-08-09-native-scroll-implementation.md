# Native-Style Scrolling Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add phased, continuous, momentum-based scrolling that feels like a macOS trackpad while preserving one-thumb edge intent and click stability.

**Architecture:** Pure timestamped dynamics convert remote touch deltas into pixel output and a bounded momentum state. `PointerController` owns Core Graphics phase emission and a cancellable main-actor momentum task; touch intent and device transports remain unchanged.

**Tech Stack:** Swift 6.2, Swift Testing, SwiftUI, CoreGraphics, macOS Tahoe 26.

## Global Constraints

- Keep right-edge eligibility at 18 percent and preserve two-finger whole-surface scrolling.
- Use pixel-based continuous events with explicit scroll and momentum phases.
- Cancel momentum on new contact, click, pause, mode change, disconnect, and quit.
- Preserve dead-zone filtering, axis locking, fractional accumulation, click stabilization, and forced mouse-state release.
- Add no dependency and emit no output without Accessibility trust.

---

### Task 1: Timestamped Scroll Dynamics

**Files:**
- Modify: `Sources/RemoMouseHardware/SiriRemoteInputFilters.swift`
- Modify: `Tests/RemoMouseHardwareTests/SiriRemoteReportDecoderTests.swift`

**Interfaces:**
- Consumes: touch deltas, scale, and monotonic timestamp.
- Produces: `SiriRemoteScrollFilter.update(dx:dy:scale:timestamp:) -> SiriRemotePixelDelta` and `SiriRemoteScrollFilter.end(timestamp:) -> SiriRemoteScrollMomentum?`.

- [ ] **Step 1: Write failing tests for recent-swipe momentum and stale-swipe rejection**

```swift
@Test func scrollMomentumRequiresARecentDeliberateSwipe() {
    var filter = SiriRemoteScrollFilter()
    _ = filter.update(dx: 0, dy: 0.02, scale: 200, timestamp: 1.00)
    _ = filter.update(dx: 0, dy: 0.03, scale: 200, timestamp: 1.02)
    #expect(filter.end(timestamp: 1.03) != nil)

    var stale = filter
    #expect(stale.end(timestamp: 1.30) == nil)
}
```

- [ ] **Step 2: Run the focused test and verify RED**

Run: `swift test --filter scrollMomentumRequiresARecentDeliberateSwipe`

Expected: compilation fails because the timestamped API and momentum type do not exist.

- [ ] **Step 3: Implement timestamped filtering and bounded momentum**

Add a public `SiriRemoteScrollMomentum` value type with `mutating func step(elapsed:) -> SiriRemotePixelDelta?`. Track the last meaningful timestamp and smoothed pixels-per-second velocity. Permit momentum only within 80 milliseconds of meaningful output and above 35 pixels per second. Apply exponential decay, stop below 4 pixels per second, and hard-stop at 650 milliseconds.

- [ ] **Step 4: Add deterministic decay and termination tests**

Advance one momentum value at 8-millisecond intervals. Assert that nonzero absolute output decreases over time, never reverses direction, and becomes `nil` by 650 milliseconds.

- [ ] **Step 5: Verify focused and full tests**

Run: `swift test --filter 'scrollMomentum|scrollFilter' && swift test --parallel`

Expected: all scroll tests and the full suite pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/RemoMouseHardware/SiriRemoteInputFilters.swift Tests/RemoMouseHardwareTests/SiriRemoteReportDecoderTests.swift
git commit -m "Add native scroll dynamics"
```

### Task 2: Continuous Scroll Phases and Momentum Clock

**Files:**
- Modify: `Sources/RemoMouseApp/PointerController.swift`
- Modify: `README.md`
- Modify: `docs/INSTALLATION.md`
- Modify: `CHANGELOG.md`

**Interfaces:**
- Consumes: timestamped filtered deltas and `SiriRemoteScrollMomentum`.
- Produces: continuous Core Graphics pixel events with begin/change/end phases and cancellable momentum events.

- [ ] **Step 1: Pass monotonic timestamps into the filter**

Use `ProcessInfo.processInfo.systemUptime` for every touch update and contact end. Start a gesture phase on the first nonzero scroll delta and end it when the contact ends or output is released.

- [ ] **Step 2: Add the cancellable momentum clock**

Advance momentum every 8 milliseconds in a main-actor task. Emit momentum begin/change/end phases. Cancel the task before any new contact, click, release, pause, mode change, disconnect, or quit.

- [ ] **Step 3: Mark generated events continuous and phase-aware**

Set `scrollWheelEventIsContinuous`, `scrollWheelEventScrollPhase`, and `scrollWheelEventMomentumPhase` on pixel scroll events. Do not post zero deltas except for the final phase event.

- [ ] **Step 4: Update public documentation**

Describe right-edge and two-finger scrolling as continuous, precision scrolling with momentum. State that a new touch stops momentum immediately.

- [ ] **Step 5: Verify app and signature**

Run: `swift test --parallel && Scripts/package-app.sh release && codesign --verify --deep --strict .build/RemoMouse.app`

Expected: tests pass, the release app packages, and the signature verifies.

- [ ] **Step 6: Commit**

```bash
git add Sources/RemoMouseApp/PointerController.swift README.md docs/INSTALLATION.md CHANGELOG.md
git commit -m "Polish trackpad-style scrolling"
```
