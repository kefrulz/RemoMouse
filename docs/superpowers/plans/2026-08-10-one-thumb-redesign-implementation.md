# One-Thumb RemoMouse Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the first-generation Siri Remote feel like a precise one-handed macOS trackpad, with anchored physical clicking, deliberate dragging, a right-thumb scroll rail, personal calibration, and a quiet native Settings experience.

**Architecture:** A pure `SiriRemoteTouchSessionInterpreter` classifies each contact once, while independent pointer and scroll filters transform locked intent into fractional output. `PointerController` remains the only Core Graphics event owner, `RemoMouseModel` coordinates connection and UI state, and a versioned ergonomic profile supplies bounded settings to both input and calibration views.

**Tech Stack:** Swift 6.2, SwiftUI, AppKit, Core Graphics, Observation, Swift Testing, existing IOKit/GameController/CMultitouch transports.

## Global Constraints

- Target macOS Tahoe 26 and the paired first-generation black Siri Remote.
- Optimize defaults for right-handed, one-hand, one-thumb use.
- Physical touch-surface press is primary click; tap-to-click is optional and off by default.
- Do not require two-finger gestures or explicit mode switching for normal pointer use.
- Keep all preferences and diagnostics local; add no account, telemetry, or network dependency.
- Use native macOS controls, materials, typography, accessibility, and appearance behavior.
- Do not expose Air Pointer unless real motion samples are observed.
- Never copy Apple production artwork.
- Every disconnect, pause, recovery, and quit path must release generated mouse and scroll state.

---

### Task 1: Preserve and commit the motion-access baseline

**Files:**
- Modify: `Sources/RemoMouseHardware/SiriRemoteHIDMonitor.swift`
- Modify: `Sources/RemoMouseHardware/SiriRemoteMotionMonitor.swift`
- Test: `Tests/RemoMouseHardwareTests/SiriRemoteHIDAccessPolicyTests.swift`

**Interfaces:**
- Consumes: `IOHIDManager`, first-generation vendor/product IDs.
- Produces: nonexclusive consumer-control access and fallback matching for usage page `0xFF00`, usage `0x10`.

- [ ] **Step 1: Run the focused regression tests**

Run: `swift test --filter 'consumerControlMonitorDoesNotStarveGameControllerMotion|rawMotionFallbackTargetsFirstGenerationVendorSensorInterface'`

Expected: both tests pass.

- [ ] **Step 2: Run the complete baseline suite**

Run: `swift test --parallel`

Expected: 47 tests pass with zero failures.

- [ ] **Step 3: Commit only the motion baseline**

```bash
git add Sources/RemoMouseHardware/SiriRemoteHIDMonitor.swift \
  Sources/RemoMouseHardware/SiriRemoteMotionMonitor.swift \
  Tests/RemoMouseHardwareTests/SiriRemoteHIDAccessPolicyTests.swift
git commit -m "Fix Siri Remote motion interface ownership"
```

### Task 2: Add a bounded ergonomic profile and persistence codec

**Files:**
- Create: `Sources/RemoMouseHardware/SiriRemoteErgonomicProfile.swift`
- Create: `Tests/RemoMouseHardwareTests/SiriRemoteErgonomicProfileTests.swift`

**Interfaces:**
- Consumes: user/calibration values as `Double` and `Bool`.
- Produces: `SiriRemoteErgonomicProfile`, `SiriRemoteHandedness`, `SiriRemoteSpeedPreset`, `validated()`, and JSON encode/decode through `Codable`.

- [ ] **Step 1: Write failing profile tests**

```swift
@Test func ergonomicProfileClampsUnsafeValues() {
    let profile = SiriRemoteErgonomicProfile(
        pointerSpeed: 50, scrollSpeed: -2, railWidth: 0.8,
        pointerDeadZone: 0, dragThreshold: 1, tapToClick: true
    ).validated()
    #expect(profile.pointerSpeed == 14)
    #expect(profile.scrollSpeed == 2)
    #expect(profile.railWidth == 0.24)
    #expect(profile.pointerDeadZone == 0.0002)
    #expect(profile.dragThreshold == 0.08)
}

@Test func ergonomicProfileRoundTripsAndRecoversFromUnknownVersion() throws {
    let encoded = try JSONEncoder().encode(SiriRemoteErgonomicProfile.balanced)
    #expect(try JSONDecoder().decode(SiriRemoteErgonomicProfile.self, from: encoded) == .balanced)
    var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    object["schemaVersion"] = 999
    let future = try JSONSerialization.data(withJSONObject: object)
    #expect(SiriRemoteErgonomicProfile.decodeOrDefault(future) == .balanced)
}
```

- [ ] **Step 2: Run tests and confirm red**

Run: `swift test --filter ergonomicProfile`

Expected: compile failure because `SiriRemoteErgonomicProfile` does not exist.

- [ ] **Step 3: Implement the profile**

Create `SiriRemoteErgonomicProfile` as `Codable`, `Equatable`, and `Sendable` with schema version `1`, right-handed default, balanced values of pointer speed `7`, scroll speed `7`, rail width `0.18`, pointer dead zone `0.00045`, drag threshold `0.032`, compression interval `0.10`, momentum enabled, and tap-to-click disabled. Clamp values in `validated()` to the exact ranges asserted by tests; `decodeOrDefault(_:)` must reject unsupported schema versions.

- [ ] **Step 4: Run focused and full tests**

Run: `swift test --filter ergonomicProfile && swift test --parallel`

Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/RemoMouseHardware/SiriRemoteErgonomicProfile.swift \
  Tests/RemoMouseHardwareTests/SiriRemoteErgonomicProfileTests.swift
git commit -m "Add ergonomic input profile"
```

### Task 3: Build the timestamp-aware pointer filter

**Files:**
- Create: `Sources/RemoMouseHardware/SiriRemotePointerFilter.swift`
- Create: `Tests/RemoMouseHardwareTests/SiriRemotePointerFilterTests.swift`

**Interfaces:**
- Consumes: `update(dx:dy:velocityX:velocityY:contactArea:timestamp:profile:)`.
- Produces: `SiriRemoteContinuousDelta(x:y:)`, preserving fractional movement and resetting across gaps over `0.10` seconds.

- [ ] **Step 1: Write failing filter tests**

```swift
@Test func pointerFilterRejectsLandingAndLargeThumbJitter() {
    var filter = SiriRemotePointerFilter()
    let profile = SiriRemoteErgonomicProfile.balanced
    #expect(filter.update(dx: 0, dy: 0, contactArea: 0.012, timestamp: 1, profile: profile) == .zero)
    #expect(filter.update(dx: 0.0003, dy: -0.0002, contactArea: 0.012, timestamp: 1.01, profile: profile) == .zero)
}

@Test func pointerFilterKeepsSlowMotionAndAcceleratesFastTravel() {
    var slow = SiriRemotePointerFilter()
    var fast = SiriRemotePointerFilter()
    let p = SiriRemoteErgonomicProfile.balanced
    let slowDelta = slow.update(dx: 0.002, dy: 0, contactArea: 0.004, timestamp: 1.01, profile: p)
    let fastDelta = fast.update(dx: 0.04, dy: 0, velocityX: 2, contactArea: 0.004, timestamp: 1.01, profile: p)
    #expect(slowDelta.x > 0)
    #expect(fastDelta.x / 0.04 > slowDelta.x / 0.002)
}

@Test func pointerFilterResetsAfterGapAndReversal() {
    var filter = SiriRemotePointerFilter()
    let p = SiriRemoteErgonomicProfile.balanced
    _ = filter.update(dx: 0.02, dy: 0, timestamp: 1, profile: p)
    #expect(filter.update(dx: -0.02, dy: 0, timestamp: 1.01, profile: p).x < 0)
    #expect(filter.update(dx: 0.20, dy: 0, timestamp: 1.30, profile: p) == .zero)
}
```

- [ ] **Step 2: Run tests and confirm red**

Run: `swift test --filter pointerFilter`

Expected: compile failure because the filter is absent.

- [ ] **Step 3: Implement the pure filter**

Use a contact-area-adjusted dead zone, measured/hardware velocity, a continuous bounded gain curve, velocity-sensitive exponential smoothing, and immediate smoothing reset on direction reversal. Treat the first update and gaps over `0.10` seconds as baseline-only. Keep output as `Double`; do not round in this type.

- [ ] **Step 4: Run focused and full tests**

Run: `swift test --filter pointerFilter && swift test --parallel`

Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/RemoMouseHardware/SiriRemotePointerFilter.swift \
  Tests/RemoMouseHardwareTests/SiriRemotePointerFilterTests.swift
git commit -m "Add adaptive one-thumb pointer filter"
```

### Task 4: Replace competing heuristics with one touch-session interpreter

**Files:**
- Create: `Sources/RemoMouseHardware/SiriRemoteTouchSessionInterpreter.swift`
- Create: `Tests/RemoMouseHardwareTests/SiriRemoteTouchSessionInterpreterTests.swift`
- Retain temporarily: `Sources/RemoMouseHardware/SiriRemoteTouchIntentFilter.swift`

**Interfaces:**
- Consumes: `update(sample:physicalPressed:profile:forceScroll:)` and `cancel()`.
- Produces: `[SiriRemoteTouchSessionAction]` with `.pointer(SiriRemoteContinuousDelta)`, `.scroll(SiriRemotePixelDelta, SiriRemoteScrollPhase)`, `.dragBegan`, `.drag(SiriRemoteContinuousDelta)`, `.tap`, and `.ended(momentum:)`.

- [ ] **Step 1: Write failing intent tests**

Cover these exact traces:

```swift
@Test func rightRailVerticalIntentLocksForWholeContact() { /* x 0.90, y 0.20 -> y 0.25 -> x 0.70 */ }
@Test func rightRailInwardTravelEscapesToPointer() { /* x 0.90 -> x 0.84 with low dy */ }
@Test func centerContactNeverBecomesScroll() { /* x 0.50 with large vertical travel */ }
@Test func physicalCompressionDoesNotMovePointer() { /* pressed, area grows, coordinates wobble */ }
@Test func deliberatePressedTravelBeginsSmoothDrag() { /* pressed > 0.10s and cumulative > threshold */ }
@Test func clickDuringPendingScrollCancelsScroll() { /* rail contact then pressed */ }
@Test func liftEndsScrollExactlyOnce() { /* locked scroll then repeated no-contact samples */ }
```

Assert state/action values, not private implementation details.

- [ ] **Step 2: Run tests and confirm red**

Run: `swift test --filter 'rightRail|centerContact|physicalCompression|deliberatePressed|clickDuringPending|liftEndsScroll'`

Expected: compile failure because the interpreter and actions are absent.

- [ ] **Step 3: Implement the state machine**

Implement explicit `resting`, `aiming`, `scrollPending`, `scrolling`, `pressed`, `dragging`, and `ended` states. The first sample establishes origin. A rail contact remains pending until vertical dominance of `1.5` over activation distance `0.024`, inward/horizontal pointer intent, or ambiguous travel of `0.048`. Pointer and scroll locks last for the entire contact. On physical press, reset the pointer filter baseline and suppress compression; after the profile's compression interval and drag threshold, emit `.dragBegan` followed by bounded accumulated movement.

- [ ] **Step 4: Feed locked scroll through `SiriRemoteScrollFilter`**

Use `profile.scrollSpeed * 28` as scale, contact area, and hardware timestamp. Emit begin only on first nonzero scroll output, changed thereafter, and end once on lift. Momentum remains bounded by the existing `SiriRemoteScrollMomentum` implementation and is disabled when `profile.momentumEnabled` is false.

- [ ] **Step 5: Run focused and full tests**

Run: `swift test --filter SiriRemoteTouchSession && swift test --parallel`

Expected: all tests pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/RemoMouseHardware/SiriRemoteTouchSessionInterpreter.swift \
  Tests/RemoMouseHardwareTests/SiriRemoteTouchSessionInterpreterTests.swift
git commit -m "Add unified one-thumb gesture interpreter"
```

### Task 5: Integrate precise intent with Core Graphics output

**Files:**
- Modify: `Sources/RemoMouseApp/PointerController.swift`
- Modify: `Sources/RemoMouseApp/RemoMouseModel.swift`
- Create: `Sources/RemoMouseApp/DisplayCoordinateResolver.swift`
- Modify: `Package.swift`
- Create: `Tests/RemoMouseAppTests/DisplayCoordinateResolverTests.swift`

**Interfaces:**
- Consumes: touch-session actions, HID button masks, current pointer location, ergonomic profile.
- Produces: correctly ordered mouse down/up/drag, pixel scroll phases, momentum, and display-clamped pointer movement.

- [ ] **Step 1: Add `RemoMouseAppTests` and failing coordinate tests**

```swift
@Test func coordinateResolverClampsAcrossDisplaysAboveAndLeftOfPrimary() {
    let frames = [CGRect(x: 0, y: 0, width: 1440, height: 900),
                  CGRect(x: -1080, y: -300, width: 1080, height: 1920)]
    #expect(DisplayCoordinateResolver.clamp(CGPoint(x: -500, y: 1200), to: frames) == CGPoint(x: -500, y: 1200))
    #expect(DisplayCoordinateResolver.clamp(CGPoint(x: 2000, y: 500), to: frames).x == 1439)
}
```

Run: `swift test --filter coordinateResolver`

Expected: compile failure because the resolver is absent.

- [ ] **Step 2: Implement coordinate resolution**

Clamp to the union of actual screen frames while selecting the nearest valid point when the union contains gaps. Never invert coordinates using only `NSScreen.screens.first`.

- [ ] **Step 3: Replace legacy multitouch heuristics in `PointerController`**

Remove `lastMultitouch`, `clickGuard`, `touchIntentFilter`, `smoothedPointerX/Y`, and `lastPointerTimestamp`. Add `touchSession`, `profile`, and `isDragging`. Route each multitouch sample through the interpreter. Post `.leftMouseDragged` after `.dragBegan`; never post `.mouseMoved` while the generated left button is down. Preserve double-click click-state values on down and up.

- [ ] **Step 4: Make button edges and touch sessions cooperate**

Physical down cancels momentum and anchors at the current pointer. Physical up posts exactly one mouse-up. Scroll pending/active is canceled by physical click. `releaseAll()` calls `touchSession.cancel()`, ends scroll/momentum once, and releases each held button once.

- [ ] **Step 5: Apply the ergonomic profile from the model**

Expose `apply(profile:)` on `PointerController`. `RemoMouseModel` owns a validated profile and applies changes atomically between contacts after calling `releaseAll()`.

- [ ] **Step 6: Run tests and build**

Run: `swift test --parallel && swift build -c release --product RemoMouse`

Expected: all tests and production build pass.

- [ ] **Step 7: Commit**

```bash
git add Package.swift Sources/RemoMouseApp/PointerController.swift \
  Sources/RemoMouseApp/RemoMouseModel.swift Sources/RemoMouseApp/DisplayCoordinateResolver.swift \
  Tests/RemoMouseAppTests/DisplayCoordinateResolverTests.swift
git commit -m "Integrate precise click drag and scrolling"
```

### Task 6: Add local settings and bounded calibration

**Files:**
- Create: `Sources/RemoMouseApp/RemoMouseSettingsStore.swift`
- Create: `Sources/RemoMouseHardware/SiriRemoteCalibrationFitter.swift`
- Create: `Tests/RemoMouseHardwareTests/SiriRemoteCalibrationFitterTests.swift`
- Modify: `Sources/RemoMouseApp/RemoMouseModel.swift`

**Interfaces:**
- Consumes: stationary contact areas/deltas, target-acquisition traces, click compression traces, drag traces, and scroll traces.
- Produces: a validated `SiriRemoteErgonomicProfile`; persists it under `Application Support/RemoMouse/settings-v1.json` with atomic writes.

- [ ] **Step 1: Write failing calibration tests**

```swift
@Test func fitterBoundsRailAndDeadZoneFromNoisyLargeThumbSamples() {
    let result = SiriRemoteCalibrationFitter.fit(
        stationaryDeltas: [0.0002, 0.0005, 0.0007],
        contactAreas: [0.004, 0.010, 0.014],
        clickTravel: [0.008, 0.012], scrollStarts: [0.86, 0.89, 0.91]
    )
    #expect((0.0002...0.0015).contains(result.pointerDeadZone))
    #expect((0.14...0.24).contains(result.railWidth))
    #expect((0.02...0.08).contains(result.dragThreshold))
}
```

- [ ] **Step 2: Run tests and confirm red**

Run: `swift test --filter fitter`

Expected: compile failure because the fitter is absent.

- [ ] **Step 3: Implement percentile-based bounded fitting**

Use robust sorted percentiles rather than averages: stationary 95th percentile for dead zone, click-travel 95th percentile plus safety margin for drag threshold, and median scroll-start distance for rail width. Return `.balanced` when required samples are empty or nonfinite. Always call `validated()`.

- [ ] **Step 4: Implement atomic settings storage**

`RemoMouseSettingsStore` loads once, falls back to `.balanced` for missing/corrupt/future data, and writes atomically. It exposes `profile`, `reset()`, and `save(_:)`; saving notifies `RemoMouseModel`, which applies the profile between sessions.

- [ ] **Step 5: Run tests and commit**

Run: `swift test --parallel`

```bash
git add Sources/RemoMouseHardware/SiriRemoteCalibrationFitter.swift \
  Tests/RemoMouseHardwareTests/SiriRemoteCalibrationFitterTests.swift \
  Sources/RemoMouseApp/RemoMouseSettingsStore.swift Sources/RemoMouseApp/RemoMouseModel.swift
git commit -m "Add personal ergonomic calibration"
```

### Task 7: Redesign the menu-bar popover and native Settings window

**Files:**
- Create: `Sources/RemoMouseApp/RemoMousePopoverView.swift`
- Create: `Sources/RemoMouseApp/RemoMouseSettingsView.swift`
- Create: `Sources/RemoMouseApp/RemoteTouchPreview.swift`
- Create: `Sources/RemoMouseApp/CalibrationView.swift`
- Modify: `Sources/RemoMouseApp/RemoMouseApp.swift`
- Modify: `Sources/RemoMouseApp/RemoMouseModel.swift`

**Interfaces:**
- Consumes: observable model connection, permission, profile, input preview, keyboard, motion availability, and diagnostics state.
- Produces: compact everyday popover plus `Settings` scene with General, Pointer & Click, Scrolling, Buttons, Air Pointer, Keyboard, and Diagnostics destinations.

- [ ] **Step 1: Extract the popover**

Move everyday controls into `RemoMousePopoverView`: connection header, prominent enable/pause button, active profile, compact speed control, contextual keyboard command, Settings link, and Quit. Remove motion capture and raw diagnostic text from this view.

- [ ] **Step 2: Build the Settings shell**

Use `NavigationSplitView` with a typed destination enum and native `Form` content. Use semantic system images and standard controls. Persist sidebar selection for the running session only.

- [ ] **Step 3: Build Pointer & Click and Scrolling controls**

Bind to a draft profile so changes preview immediately and can be canceled or reset. Show semantic Precise/Balanced/Fast presets first, advanced numeric controls in a `DisclosureGroup`, tap-to-click off by default, rail width `14...24%`, and momentum toggle. `RemoteTouchPreview` draws only an abstract rounded surface, contact ellipse, and rail tint.

- [ ] **Step 4: Build guided calibration**

Create six short stages matching the design spec. Collect model-provided live samples without posting pointer output inside the calibration preview. Fit and preview a candidate profile, then require Apply or Cancel. Respect Reduce Motion and provide VoiceOver instructions and keyboard alternatives.

- [ ] **Step 5: Move engineering controls to Diagnostics**

Put permission status, last input, reconnect guidance, redacted export, and motion capture in Diagnostics. Air Pointer settings remain disabled with an explanation until `hasAirPointer` is true.

- [ ] **Step 6: Verify UI compilation and accessibility surface**

Run: `swift test --parallel && swift build -c release --product RemoMouse`

Expected: build and tests pass; no hard-coded foreground/background colors; every icon-only control has an accessibility label.

- [ ] **Step 7: Commit**

```bash
git add Sources/RemoMouseApp/RemoMousePopoverView.swift \
  Sources/RemoMouseApp/RemoMouseSettingsView.swift Sources/RemoMouseApp/RemoteTouchPreview.swift \
  Sources/RemoMouseApp/CalibrationView.swift Sources/RemoMouseApp/RemoMouseApp.swift \
  Sources/RemoMouseApp/RemoMouseModel.swift
git commit -m "Redesign RemoMouse for one-thumb use"
```

### Task 8: Package, install, and conduct the hardware checkpoint

**Files:**
- Modify if required by findings: input and app files from Tasks 2–7.
- Update: `README.md`
- Update: `docs/INSTALLATION.md`

**Interfaces:**
- Consumes: production app and paired remote.
- Produces: installed signed checkpoint and a concise hardware test result.

- [ ] **Step 1: Run fresh automated verification**

Run: `swift test --parallel && git diff --check`

Expected: every test passes and diff check is clean.

- [ ] **Step 2: Build and sign the production app**

```bash
Scripts/package-app.sh release
codesign --force --deep --sign 'Apple Development: Ovidiu Ciurila (4K2LCXGTHJ)' \
  --options runtime .build/RemoMouse.app
codesign --verify --deep --strict --verbose=2 .build/RemoMouse.app
```

- [ ] **Step 3: Install without changing the designated path**

```bash
pkill -x RemoMouse 2>/dev/null || true
/usr/bin/ditto .build/RemoMouse.app /Applications/RemoMouse.app
open -a /Applications/RemoMouse.app
```

- [ ] **Step 4: Ask the user for the first hardware checkpoint**

Test only these four actions first:

1. click ten small controls without press-induced cursor movement;
2. click-hold-drag a window or selected item three times;
3. begin on the right edge and slowly scroll a page;
4. flick from the right edge and immediately stop momentum with a new touch.

Record exact failures before tuning. Do not ask the user to adjust numeric settings.

- [ ] **Step 5: Tune from evidence and rerun regression tests**

Change only bounded profile defaults or pure filters implicated by the hardware result. Add a sanitized deterministic regression trace for each corrected failure. Rebuild and reinstall once.

- [ ] **Step 6: Run sleep/wake acceptance**

Ask the user to let the remote sleep, press one button, and confirm pointer recovery. Repeat ten cycles only after the four core interactions pass.

- [ ] **Step 7: Update user documentation and commit**

Document one-thumb defaults, the right-thumb rail, physical click/drag behavior, calibration, Accessibility continuity, and sleep/wake recovery.

```bash
git add README.md docs/INSTALLATION.md
git commit -m "Document one-thumb RemoMouse controls"
```

- [ ] **Step 8: Final verification before GitHub publication**

Run: `swift test --parallel && Scripts/package-app.sh release && codesign --verify --deep --strict .build/RemoMouse.app && git status --short`

Expected: tests/build/signature pass; worktree contains no unintended changes. GitHub publication and release remain a separate explicit gate after local hardware acceptance.
