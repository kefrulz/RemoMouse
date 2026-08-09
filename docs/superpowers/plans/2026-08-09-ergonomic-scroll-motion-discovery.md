# Ergonomic Scroll and Motion Discovery Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add reliable one-thumb right-edge scrolling and capture a sanitized first-generation Siri Remote sensor trace that makes the Air Pointer decoder concrete and testable.

**Architecture:** A pure touch-intent filter decides pointer versus scroll for the lifetime of each contact. A separate passive sensor monitor captures only the remote's HID sensor interfaces and never generates cursor output; decoded Air Pointer behavior follows in a second plan after the target hardware trace establishes report layout and scale.

**Tech Stack:** Swift 6.2, Swift Testing, IOKit HID, SwiftUI, CoreGraphics, macOS Tahoe 26.

## Global Constraints

- Match only Apple vendor ID 76 and product ID 621.
- Do not seize sensor interfaces or built-in Mac hardware.
- Keep raw motion captures local and redact device identity before any export.
- Do not expose Air Pointer mode until a validated motion trace exists.
- Preserve click stabilization, fractional scroll accumulation, and forced mouse-state release.

---

### Task 1: Contact-Lifetime Touch Intent

**Files:**
- Create: `Sources/RemoMouseHardware/SiriRemoteTouchIntentFilter.swift`
- Modify: `Tests/RemoMouseHardwareTests/SiriRemoteReportDecoderTests.swift`

**Interfaces:**
- Consumes: normalized touch coordinates in the closed range `0...1`.
- Produces: `SiriRemoteTouchIntentFilter.update(x:y:isContact:) -> SiriRemoteTouchIntent` where intent is `.pointer`, `.verticalScroll`, or `.ended`.

- [ ] **Step 1: Write the failing intent tests**

```swift
@Test func rightEdgeVerticalGestureLocksToScrollForContactLifetime() {
    var filter = SiriRemoteTouchIntentFilter(edgeWidth: 0.18, activationDistance: 0.024)
    #expect(filter.update(x: 0.90, y: 0.20, isContact: true) == .pointer)
    #expect(filter.update(x: 0.91, y: 0.25, isContact: true) == .verticalScroll)
    #expect(filter.update(x: 0.70, y: 0.30, isContact: true) == .verticalScroll)
    #expect(filter.update(x: 0.70, y: 0.30, isContact: false) == .ended)
}

@Test func centerGestureNeverBecomesEdgeScroll() {
    var filter = SiriRemoteTouchIntentFilter(edgeWidth: 0.18, activationDistance: 0.024)
    _ = filter.update(x: 0.50, y: 0.20, isContact: true)
    #expect(filter.update(x: 0.50, y: 0.40, isContact: true) == .pointer)
}
```

- [ ] **Step 2: Run the tests and verify RED**

Run: `swift test --filter 'rightEdgeVerticalGesture|centerGestureNever'`

Expected: compilation fails because `SiriRemoteTouchIntentFilter` does not exist.

- [ ] **Step 3: Implement the pure state machine**

```swift
public enum SiriRemoteTouchIntent: Equatable, Sendable {
    case pointer
    case verticalScroll
    case ended
}

public struct SiriRemoteTouchIntentFilter: Sendable {
    public init(edgeWidth: Double = 0.18, activationDistance: Double = 0.024)
    public mutating func update(x: Double, y: Double, isContact: Bool) -> SiriRemoteTouchIntent
    public mutating func reset()
}
```

The first contact records its origin and edge eligibility. Scroll locks only when vertical displacement exceeds `activationDistance` and is at least 1.5 times horizontal displacement. An ineligible contact always remains `.pointer`.

- [ ] **Step 4: Verify GREEN**

Run: `swift test --filter 'rightEdgeVerticalGesture|centerGestureNever'`

Expected: both tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/RemoMouseHardware/SiriRemoteTouchIntentFilter.swift Tests/RemoMouseHardwareTests/SiriRemoteReportDecoderTests.swift
git commit -m "Add one-thumb edge scroll intent"
```

### Task 2: Integrate Edge Scroll and Preserve Click Stability

**Files:**
- Modify: `Sources/RemoMouseApp/PointerController.swift`
- Modify: `Sources/RemoMouseApp/RemoMouseModel.swift`
- Modify: `README.md`

**Interfaces:**
- Consumes: `SiriRemoteMultitouchSample` and `SiriRemoteTouchIntentFilter`.
- Produces: pointer output for center contacts and filtered vertical scroll for right-edge contacts.

- [ ] **Step 1: Route each touch frame through the intent filter**

In `PointerController.handle(_:mode:)`, update the filter before calculating output. Use scroll output when the mode is `.scroll`, the touch count is greater than one, or the contact intent is `.verticalScroll`. Reset the intent and scroll filters on contact end, mode change, pause, and disconnect.

- [ ] **Step 2: Keep click stabilization ahead of both output routes**

When `SiriRemoteClickGuard.suppressesMotion` is true, update `lastMultitouch` but emit neither pointer nor scroll output. After 120 milliseconds, permit drag movement from the updated baseline.

- [ ] **Step 3: Update user documentation**

Document right-edge one-thumb scrolling in the default controls and installation guide. Preserve two-finger scrolling as an optional whole-surface path.

- [ ] **Step 4: Verify**

Run: `swift test --parallel && Scripts/package-app.sh debug && codesign --verify --deep --strict .build/RemoMouse.app`

Expected: all tests pass and the app signature verifies.

- [ ] **Step 5: Commit**

```bash
git add Sources/RemoMouseApp/PointerController.swift Sources/RemoMouseApp/RemoMouseModel.swift README.md docs/INSTALLATION.md
git commit -m "Polish thumb scrolling and click stability"
```

### Task 3: Passive Remote Sensor Monitor

**Files:**
- Create: `Sources/RemoMouseHardware/SiriRemoteMotionMonitor.swift`
- Create: `Sources/RemoMouseHardware/SiriRemoteMotionCapture.swift`
- Create: `Tests/RemoMouseHardwareTests/SiriRemoteMotionCaptureTests.swift`

**Interfaces:**
- Produces: `SiriRemoteRawMotionReport(reportID:bytes:timestampNanoseconds:)` and a bounded local JSON-lines capture.
- Matches: vendor 76, product 621, primary usage page 32; no seize option.

- [ ] **Step 1: Write failing capture-bound tests**

```swift
@Test func motionCaptureStopsAtReportAndByteLimits() {
    var budget = SiriRemoteMotionCaptureBudget(maxReports: 2, maxBytes: 8)
    #expect(budget.record(byteCount: 4) == .accepted)
    #expect(budget.record(byteCount: 4) == .accepted)
    #expect(budget.record(byteCount: 1) == .limitReached)
    #expect(budget.record(byteCount: 1) == .ignored)
}
```

- [ ] **Step 2: Verify RED**

Run: `swift test --filter motionCaptureStopsAtReportAndByteLimits`

Expected: compilation fails because the budget type does not exist.

- [ ] **Step 3: Implement the budget and report model**

```swift
public struct SiriRemoteRawMotionReport: Sendable {
    public let reportID: UInt32
    public let bytes: Data
    public let timestampNanoseconds: UInt64
}

public struct SiriRemoteMotionCaptureBudget: Sendable {
    public enum Decision: Equatable, Sendable { case accepted, limitReached, ignored }
    public init(maxReports: Int = 5_000, maxBytes: Int = 8 * 1_024 * 1_024)
    public mutating func record(byteCount: Int) -> Decision
}
```

- [ ] **Step 4: Implement passive IOKit monitoring**

Create an `IOHIDManager` matching vendor 76, product 621, primary usage page 32. Register device matching, removal, and input-report callbacks. Open with `kIOHIDOptionsTypeNone`, allocate buffers from `kIOHIDMaxInputReportSizeKey`, timestamp at callback receipt, and expose an `AsyncStream<SiriRemoteRawMotionReport>`.

- [ ] **Step 5: Verify GREEN and full suite**

Run: `swift test --parallel`

Expected: all tests pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/RemoMouseHardware/SiriRemoteMotionMonitor.swift Sources/RemoMouseHardware/SiriRemoteMotionCapture.swift Tests/RemoMouseHardwareTests/SiriRemoteMotionCaptureTests.swift
git commit -m "Capture Siri Remote motion reports"
```

### Task 4: Controlled Hardware Motion Trace

**Files:**
- Modify: `Sources/RemoMouseApp/RemoMouseModel.swift`
- Modify: `Sources/RemoMouseApp/RemoMouseApp.swift`
- Create: `docs/hardware/first-generation-motion-report.md`

**Interfaces:**
- Consumes: `SiriRemoteMotionMonitor` reports.
- Produces: one local raw capture and one sanitized Markdown capability summary.

- [ ] **Step 1: Add a diagnostics-only motion capture action**

The menu action starts a 20-second bounded capture with this script: hold still 3 seconds; yaw right then left; pitch up then down; roll clockwise then counterclockwise; hold still 3 seconds. Show elapsed time and report count. Raw bytes remain under Application Support.

- [ ] **Step 2: Run the target hardware session**

Run the packaged app, wake the A1513/A1962 remote, perform the on-screen script once, and stop capture automatically at 20 seconds.

- [ ] **Step 3: Analyze report structure**

Confirm whether at least two sensor axes vary monotonically with the controlled rotations, identify report IDs and stable byte ranges, and calculate sample cadence. Do not infer axis scale from uncontrolled motion.

- [ ] **Step 4: Write the sanitized capability result**

Record only macOS version, remote generation, report IDs, lengths, cadence, identified axes, and a SHA-256 digest of the local trace. Exclude raw bytes, serial, Bluetooth address, username, and paths.

- [ ] **Step 5: Apply the release gate**

If two usable rotation axes and a stable neutral region are validated, create the concrete Air Pointer decoder plan using the sanitized fixture. Otherwise keep Air Pointer absent from v0.1.0 and create a public issue containing the documented compatibility blocker.

- [ ] **Step 6: Verify privacy and commit**

Run: `rg -n '/Users/[^/ ]+|([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}|([0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}' docs/hardware/first-generation-motion-report.md; test $? -eq 1`

Then:

```bash
git add Sources/RemoMouseApp/RemoMouseModel.swift Sources/RemoMouseApp/RemoMouseApp.swift docs/hardware/first-generation-motion-report.md
git commit -m "Validate Siri Remote motion input"
```
