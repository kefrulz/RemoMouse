# RemoMouse Hardware Validation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce a tested macOS Tahoe probe app that discovers the paired first-generation Siri Remote through GameController and CoreHID, records sanitized input sessions, and generates the evidence needed to implement RemoMouse's production transport.

**Architecture:** A Swift Package separates stable remote-domain models from Apple-framework adapters, capture persistence, and the probe UI. GameController is the preferred input path; CoreHID inventories and monitors non-built-in HID devices as the fallback. A bundled debug app supplies the Info.plist keys that a `swift -e` experiment cannot supply, especially `GCSupportsMultipleMicroGamepads`.

**Tech Stack:** Swift 6.3, SwiftUI, AppKit, GameController, CoreHID, CryptoKit, Swift Testing, Swift Package Manager, shell packaging, GitHub Actions on `macos-26` with Xcode 26.6.

## Global Constraints

- Target macOS Tahoe 26.0 or newer; validate locally on macOS 26.5.1 and Xcode 26.6.
- Primary hardware is the paired first-generation black Siri Remote / Apple TV Remote.
- Keep every remote identifier, Bluetooth address, username, home path, and unredacted report capture out of Git.
- Use public GameController and CoreHID APIs first; do not add a kernel extension, DriverKit extension, or private framework in this milestone.
- Do not seize an HID device during discovery or passive capture.
- Keep transport and UI work off each other's critical paths.
- Add no third-party runtime dependencies.
- The private GitHub repository is the source of truth; changes after bootstrap use `codex/` branches and pull requests.
- Hardware-dependent checks run locally; deterministic fixtures and pure mappings run in GitHub Actions.

---

## Planned File Structure

```text
.
├── .github/
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug.yml
│   │   └── hardware.yml
│   ├── pull_request_template.md
│   └── workflows/ci.yml
├── Resources/ProbeInfo.plist
├── Scripts/package-probe-app.sh
├── Sources/
│   ├── RemoMouseDomain/
│   │   ├── CapabilityReport.swift
│   │   ├── DeviceIdentity.swift
│   │   ├── ProbeState.swift
│   │   ├── RemoteEvent.swift
│   │   └── SensitiveValueRedactor.swift
│   ├── RemoMouseHardware/
│   │   ├── HardwareModule.swift
│   │   ├── CoreHIDInventory.swift
│   │   ├── GameControllerEventMapper.swift
│   │   ├── GameControllerTransport.swift
│   │   └── RemoteTransport.swift
│   ├── RemoMouseCapture/
│   │   ├── CaptureModule.swift
│   │   ├── CaptureDocument.swift
│   │   ├── EventRecorder.swift
│   │   └── ProbeReportRenderer.swift
│   └── RemoMouseProbe/
│       ├── ProbeModel.swift
│       ├── ProbeView.swift
│       └── RemoMouseProbeApp.swift
├── Tests/
│   ├── RemoMouseDomainTests/
│   ├── RemoMouseHardwareTests/
│   └── RemoMouseCaptureTests/
├── .gitignore
├── Package.swift
└── README.md
```

`RemoMouseDomain` owns only portable values. `RemoMouseHardware` imports Apple input frameworks and emits domain events. `RemoMouseCapture` owns JSON Lines persistence and sanitized Markdown generation. `RemoMouseProbe` is a disposable diagnostic shell that is replaced by the production menu-bar shell in a subsequent approved plan.

---

### Task 1: Repository and Probe-App Foundation

**Files:**
- Create: `.gitignore`
- Create: `Package.swift`
- Create: `Resources/ProbeInfo.plist`
- Create: `Scripts/package-probe-app.sh`
- Create: `Sources/RemoMouseProbe/RemoMouseProbeApp.swift`
- Create: `Sources/RemoMouseProbe/ProbeView.swift`
- Create: `Sources/RemoMouseHardware/HardwareModule.swift`
- Create: `Sources/RemoMouseCapture/CaptureModule.swift`
- Create: `README.md`
- Create: `.github/workflows/ci.yml`
- Create: `.github/pull_request_template.md`
- Create: `.github/ISSUE_TEMPLATE/bug.yml`
- Create: `.github/ISSUE_TEMPLATE/hardware.yml`
- Test: `Tests/RemoMouseDomainTests/FoundationTests.swift`

**Interfaces:**
- Consumes: Xcode 26.6 and the macOS 26 SDK.
- Produces: SwiftPM products `RemoMouseDomain`, `RemoMouseHardware`, `RemoMouseCapture`, and `RemoMouseProbe`; script `Scripts/package-probe-app.sh [debug|release]`.

- [ ] **Step 1: Create a hardware-validation issue and branch**

Create GitHub issue `Hardware validation: identify first-generation Siri Remote input paths` with the acceptance criteria from this plan. Create and switch to `codex/hardware-validation`, then record the issue number in the branch's draft pull request body.

- [ ] **Step 2: Write the failing foundation test**

```swift
import Testing
@testable import RemoMouseDomain

@Test func packageExposesDomainModule() {
    #expect(RemoteGeneration.firstGeneration.displayName == "Siri Remote (1st generation)")
}
```

- [ ] **Step 3: Run the test to verify it fails**

Run: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`

Expected: failure because `Package.swift`, `RemoMouseDomain`, and `RemoteGeneration` do not exist.

- [ ] **Step 4: Create the package manifest and minimal domain type**

Use `// swift-tools-version: 6.2`, declare `.macOS(.v26)`, and define the four products and targets from the file map. Link `GameController` and `CoreHID` only from `RemoMouseHardware`; link `SwiftUI` and `AppKit` only from `RemoMouseProbe`; link `CryptoKit` from `RemoMouseDomain`.

Create the initial type in `Sources/RemoMouseDomain/DeviceIdentity.swift`:

```swift
public enum RemoteGeneration: String, Codable, Sendable {
    case firstGeneration

    public var displayName: String { "Siri Remote (1st generation)" }
}
```

Give the two not-yet-populated library targets one compile-safe marker each:

```swift
public enum RemoMouseHardwareModule {}
```

```swift
public enum RemoMouseCaptureModule {}
```

- [ ] **Step 5: Add the bundled probe shell**

`ProbeInfo.plist` must contain these exact behavior keys in addition to normal bundle metadata:

```xml
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSBluetoothAlwaysUsageDescription</key>
<string>RemoMouse uses Bluetooth to receive input from your paired Siri Remote.</string>
<key>GCSupportsMultipleMicroGamepads</key><true/>
<key>LSUIElement</key><false/>
```

`Scripts/package-probe-app.sh` must run `swift build --configuration "$configuration" --product RemoMouseProbe`, recreate `.build/RemoMouseProbe.app`, copy the executable to `Contents/MacOS/RemoMouseProbe`, copy the checked-in plist to `Contents/Info.plist`, and perform ad-hoc signing with `codesign --force --deep --sign -`.

The minimal app is:

```swift
import SwiftUI

@main
struct RemoMouseProbeApp: App {
    var body: some Scene {
        WindowGroup("RemoMouse Hardware Probe") { ProbeView() }
    }
}
```

The initial view is intentionally diagnostic:

```swift
import SwiftUI

struct ProbeView: View {
    var body: some View {
        ContentUnavailableView(
            "Hardware probe not started",
            systemImage: "appletvremote.gen1",
            description: Text("The capture controls arrive in the hardware-validation branch.")
        )
        .frame(minWidth: 560, minHeight: 420)
    }
}
```

- [ ] **Step 6: Add repository hygiene and CI**

Ignore `.build/`, `DerivedData/`, `*.xcuserstate`, `.DS_Store`, `Captures/`, `*.remocapture`, signing files, provisioning profiles, and exported diagnostics. Configure `.github/workflows/ci.yml` for `pull_request`, pushes to `main`, and `workflow_dispatch`, with:

```yaml
permissions:
  contents: read
concurrency:
  group: ci-${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
jobs:
  test:
    name: CI
    runs-on: macos-26
    timeout-minutes: 15
    env:
      DEVELOPER_DIR: /Applications/Xcode_26.6.app/Contents/Developer
    steps:
      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4
      - run: swift --version
      - run: swift test --parallel
      - run: Scripts/package-probe-app.sh debug
      - run: git diff --exit-code
```

- [ ] **Step 7: Run foundation verification**

Run:

```bash
swift test
Scripts/package-probe-app.sh debug
plutil -lint Resources/ProbeInfo.plist
codesign --verify --deep --strict .build/RemoMouseProbe.app
git diff --check
```

Expected: the test passes, plist lint reports `OK`, code-sign verification exits zero, and Git checks are clean.

- [ ] **Step 8: Commit the foundation**

```bash
git add .gitignore Package.swift Resources Scripts Sources/RemoMouseProbe Tests/RemoMouseDomainTests README.md .github
git commit -m "Bootstrap hardware probe"
```

---

### Task 2: Remote Domain Model and Redaction

**Files:**
- Modify: `Sources/RemoMouseDomain/DeviceIdentity.swift`
- Create: `Sources/RemoMouseDomain/RemoteEvent.swift`
- Create: `Sources/RemoMouseDomain/CapabilityReport.swift`
- Create: `Sources/RemoMouseDomain/SensitiveValueRedactor.swift`
- Test: `Tests/RemoMouseDomainTests/RemoteEventTests.swift`
- Test: `Tests/RemoMouseDomainTests/SensitiveValueRedactorTests.swift`

**Interfaces:**
- Consumes: `RemoteGeneration` from Task 1.
- Produces: `RemoteEvent`, `RemoteButton`, `TouchSample`, `MotionSample`, `DeviceIdentity`, `CapabilityReport`, and `SensitiveValueRedactor.redact(_:)`.

- [ ] **Step 1: Write failing event round-trip tests**

```swift
@Test func touchEventRoundTripsThroughJSON() throws {
    let event = RemoteEvent.touch(.init(
        timestampNanoseconds: 42,
        x: 0.25,
        y: -0.75,
        phase: .moved
    ))
    let data = try JSONEncoder().encode(event)
    #expect(try JSONDecoder().decode(RemoteEvent.self, from: data) == event)
}
```

Add equivalent cases for button, motion, battery, connected, and disconnected events.

- [ ] **Step 2: Run tests and verify missing-type failures**

Run: `swift test --filter RemoMouseDomainTests`

Expected: compile failure naming `RemoteEvent`, `TouchSample`, and related missing types.

- [ ] **Step 3: Implement immutable, Sendable event values**

Define `RemoteButton` cases `touchClick`, `menu`, `home`, `playPause`, `volumeUp`, `volumeDown`, and `siri`. Define `TouchPhase` cases `began`, `moved`, and `ended`. Make every event value `Codable`, `Equatable`, and `Sendable`. Use `UInt64` monotonic nanoseconds and normalized `Double` axes in `-1...1`; keep clamping in transport mappers, not in the value initializers.

Use this event shape:

```swift
public enum RemoteEvent: Codable, Equatable, Sendable {
    case connected(DeviceIdentity)
    case disconnected(reason: String)
    case touch(TouchSample)
    case button(timestampNanoseconds: UInt64, button: RemoteButton, isPressed: Bool)
    case motion(MotionSample)
    case battery(timestampNanoseconds: UInt64, percentage: Int)
}
```

- [ ] **Step 4: Write failing redaction tests**

```swift
@Test func redactorRemovesSensitiveValues() {
    let redactor = SensitiveValueRedactor(sensitiveValues: [
        "REMOTE-SERIAL-EXAMPLE", "REMOTE-ADDRESS-EXAMPLE", "/Users/example"
    ])
    let output = redactor.redact("REMOTE-SERIAL-EXAMPLE at REMOTE-ADDRESS-EXAMPLE in /Users/example")
    #expect(!output.contains("REMOTE-SERIAL-EXAMPLE"))
    #expect(!output.contains("REMOTE-ADDRESS-EXAMPLE"))
    #expect(!output.contains("/Users/example"))
    #expect(output.contains("<redacted:"))
}
```

- [ ] **Step 5: Implement deterministic redaction and capability reporting**

`SensitiveValueRedactor` replaces each nonempty sensitive value with `<redacted:` plus the first 12 lowercase hexadecimal characters of its SHA-256 digest plus `>`. Sort sensitive strings longest-first before replacement so a path prefix cannot partially expose a longer value.

`CapabilityReport` contains the sanitized device identity, transport name, observed buttons, `hasTouch`, `hasMotion`, `hasBattery`, report IDs, and warnings. Its initializer sorts and deduplicates collections so JSON and Markdown output are deterministic.

- [ ] **Step 6: Verify and commit domain types**

Run: `swift test --filter RemoMouseDomainTests && git diff --check`

Expected: all domain tests pass.

```bash
git add Sources/RemoMouseDomain Tests/RemoMouseDomainTests
git commit -m "Model remote input safely"
```

---

### Task 3: GameController Discovery and Event Mapping

**Files:**
- Create: `Sources/RemoMouseHardware/RemoteTransport.swift`
- Create: `Sources/RemoMouseHardware/GameControllerEventMapper.swift`
- Create: `Sources/RemoMouseHardware/GameControllerTransport.swift`
- Test: `Tests/RemoMouseHardwareTests/GameControllerEventMapperTests.swift`

**Interfaces:**
- Consumes: domain types from Task 2.
- Produces: protocol `RemoteTransport`, value `GameControllerSample`, mapper `GameControllerEventMapper.map(previous:current:timestampNanoseconds:)`, and actor `GameControllerTransport`.

- [ ] **Step 1: Write failing mapper tests**

Test an initial touch sample, movement, release, each button edge, clamping outside `-1...1`, and unchanged-sample suppression. Example:

```swift
@Test func mapperEmitsOnlyChangedButtonEdges() {
    let previous = GameControllerSample.neutral
    var current = previous
    current.buttonA = true
    let events = GameControllerEventMapper.map(
        previous: previous,
        current: current,
        timestampNanoseconds: 10
    )
    #expect(events == [.button(timestampNanoseconds: 10, button: .touchClick, isPressed: true)])
    #expect(GameControllerEventMapper.map(previous: current, current: current, timestampNanoseconds: 11).isEmpty)
}
```

- [ ] **Step 2: Run mapper tests and verify failure**

Run: `swift test --filter GameControllerEventMapperTests`

Expected: compile failure because mapper types do not exist.

- [ ] **Step 3: Implement the transport boundary and pure mapper**

```swift
public protocol RemoteTransport: Sendable {
    var name: String { get }
    func capabilities() async throws -> CapabilityReport
    func events() async -> AsyncThrowingStream<RemoteEvent, any Error>
    func stop() async
}
```

`GameControllerSample` stores D-pad x/y, `isTouching`, A, X, Menu, Home, and motion vectors. The mapper interprets A as `touchClick`, X as `playPause`, Menu as `menu`, Home as `home`, and the analog D-pad as touch. It emits `.began` when `isTouching` changes false-to-true, `.moved` for changed coordinates while touching, and `.ended` when contact ends.

- [ ] **Step 4: Implement GameController discovery**

`GameControllerTransport` must:

1. subscribe to `GCControllerDidConnect` and `GCControllerDidDisconnect` before calling `GCController.startWirelessControllerDiscovery`;
2. inspect existing `GCController.controllers()` immediately;
3. accept only `GCProductCategorySiriRemote1stGen` or a coalesced category with a non-nil `microGamepad`;
4. set `microGamepad.reportsAbsoluteDpadValues = true` and `allowsRotation = false`;
5. assign `valueChangedHandler` and `motion?.valueChangedHandler` without retaining the controller through the transport actor;
6. emit `.connected` only after a matching controller is configured;
7. release handlers and finish its stream on `stop()`.

All GameController callbacks capture a `GameControllerSample` and send it into the actor. Only the pure mapper decides which domain events to emit.

- [ ] **Step 5: Verify GameController code and package**

Run:

```bash
swift test --filter RemoMouseHardwareTests
swift build --product RemoMouseProbe
Scripts/package-probe-app.sh debug
```

Expected: mapper tests and compilation pass without a connected controller.

- [ ] **Step 6: Commit GameController support**

```bash
git add Sources/RemoMouseHardware Tests/RemoMouseHardwareTests
git commit -m "Discover Siri Remote controllers"
```

---

### Task 4: CoreHID Inventory and Passive Report Monitoring

**Files:**
- Create: `Sources/RemoMouseHardware/CoreHIDInventory.swift`
- Test: `Tests/RemoMouseHardwareTests/CoreHIDInventoryTests.swift`

**Interfaces:**
- Consumes: `CapabilityReport`, `DeviceIdentity`, and redaction from Task 2.
- Produces: `HIDDeviceSummary`, `HIDInventoryEvent`, and actor `CoreHIDInventory` with `events() async -> AsyncThrowingStream<HIDInventoryEvent, any Error>`.

- [ ] **Step 1: Write failing device-summary tests**

Test that built-in devices are rejected, raw serial numbers are excluded, transport and report descriptor metadata survive sanitization, and report IDs sort numerically.

```swift
@Test func candidateRequiresExternalAppleDevice() {
    #expect(HIDDeviceSummary(vendorID: 1452, productID: 1, isBuiltIn: false).isRemoteCandidate)
    #expect(!HIDDeviceSummary(vendorID: 1452, productID: 1, isBuiltIn: true).isRemoteCandidate)
    #expect(!HIDDeviceSummary(vendorID: 0, productID: 1, isBuiltIn: false).isRemoteCandidate)
}
```

- [ ] **Step 2: Run tests and verify failure**

Run: `swift test --filter CoreHIDInventoryTests`

Expected: compile failure because inventory types do not exist.

- [ ] **Step 3: Implement passive CoreHID discovery**

Create one `HIDDeviceManager` and monitor with criteria `DeviceMatchingCriteria(isBuiltIn: false)`. For each `.deviceMatched(reference)`, construct `HIDDeviceClient(deviceReference:)`, read its public descriptor, usages, vendor/product IDs, transport, product, manufacturer, and element metadata, then publish a sanitized `.matched(HIDDeviceSummary)` event.

For candidate Apple devices, call:

```swift
client.monitorNotifications(
    reportIDsToMonitor: [HIDReportID(0)...HIDReportID(255)],
    elementsToMonitor: client.elements
)
```

Forward `.inputReport` as a local-only `HIDInventoryEvent.report(deviceToken:reportID:bytes:timestampNanoseconds:)`. Never call `seizeDevice()`. Never place the device serial, unique ID, or full descriptor description into logs. Hash the client reference and sensitive strings into the stable redacted token from Task 2.

- [ ] **Step 4: Bound report storage and error behavior**

Keep at most 10,000 raw reports or 16 MiB per capture, whichever occurs first. At the limit, emit `.warning("Raw report capture limit reached")` once and continue capability observation without retaining more bytes. A device removal emits `.removed(deviceToken:)` and cancels only that client's monitor task.

- [ ] **Step 5: Verify and commit CoreHID inventory**

Run: `swift test --filter RemoMouseHardwareTests && swift build`

Expected: all hardware-unit tests pass without requiring HID access.

```bash
git add Sources/RemoMouseHardware/CoreHIDInventory.swift Tests/RemoMouseHardwareTests/CoreHIDInventoryTests.swift
git commit -m "Inspect external HID reports"
```

---

### Task 5: Sanitized Capture and Generated Hardware Report

**Files:**
- Create: `Sources/RemoMouseCapture/CaptureDocument.swift`
- Create: `Sources/RemoMouseCapture/EventRecorder.swift`
- Create: `Sources/RemoMouseCapture/ProbeReportRenderer.swift`
- Test: `Tests/RemoMouseCaptureTests/EventRecorderTests.swift`
- Test: `Tests/RemoMouseCaptureTests/ProbeReportRendererTests.swift`

**Interfaces:**
- Consumes: domain events and HID inventory events from Tasks 2–4.
- Produces: actor `EventRecorder`, `CaptureDocument`, and `ProbeReportRenderer.markdown(for:)`.

- [ ] **Step 1: Write failing recorder tests with a temporary directory**

```swift
@Test func recorderWritesOrderedJSONLines() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let recorder = try EventRecorder(directory: folder)
    try await recorder.append(.remote(.button(
        timestampNanoseconds: 2, button: .menu, isPressed: true
    )))
    try await recorder.append(.note(timestampNanoseconds: 3, value: "menu pressed"))
    let document = try await recorder.finish()
    #expect(document.records.map(\.timestampNanoseconds) == [2, 3])
}
```

Add tests for the 10,000-report limit, deterministic sorting, interrupted-file recovery, and absence of supplied sensitive values.

- [ ] **Step 2: Run capture tests and verify failure**

Run: `swift test --filter RemoMouseCaptureTests`

Expected: compile failure because capture types do not exist.

- [ ] **Step 3: Implement atomic capture persistence**

`EventRecorder` writes newline-delimited JSON to a `.partial` file in `~/Library/Application Support/RemoMouse/Captures` by default. `finish()` flushes, closes, atomically renames to `<ISO8601>-hardware.remocapture`, decodes it into `CaptureDocument`, and returns the document. On launch, partial files decode every complete line and are offered as recovered captures; malformed final bytes are ignored and reported as one warning.

Each record is either a domain event, HID report, sanitized device summary, note, or warning. Apply `SensitiveValueRedactor` before bytes reach disk.

- [ ] **Step 4: Write the failing Markdown renderer test**

Use a fixed capture fixture and assert an exact document containing:

```markdown
# Siri Remote Hardware Report

- GameController detected: Yes
- CoreHID candidate detected: Yes
- Touch observed: Yes
- Motion observed: No
- Battery observed: No
- Captured buttons: menu, touchClick
- HID report IDs: 1, 2
```

Also assert that the Markdown contains no serial, address, username, or home path supplied to the redactor.

- [ ] **Step 5: Implement deterministic report rendering**

`ProbeReportRenderer.markdown(for:)` derives every Yes/No and list value from the capture. It includes OS build, app version, transport observations, event counts, report IDs, button matrix, touch ranges, motion ranges, warnings, and the capture SHA-256. Missing capabilities render as `No`; the report never emits blank cells or placeholder language.

- [ ] **Step 6: Verify and commit capture support**

Run: `swift test --filter RemoMouseCaptureTests && git diff --check`

Expected: capture and renderer tests pass.

```bash
git add Sources/RemoMouseCapture Tests/RemoMouseCaptureTests
git commit -m "Record sanitized remote sessions"
```

---

### Task 6: Live Probe UI and Hardware Acceptance Run

**Files:**
- Create: `Sources/RemoMouseProbe/ProbeModel.swift`
- Modify: `Sources/RemoMouseProbe/ProbeView.swift`
- Modify: `Sources/RemoMouseProbe/RemoMouseProbeApp.swift`
- Create: `Sources/RemoMouseDomain/ProbeState.swift`
- Create: `docs/hardware/first-generation-siri-remote.md` through the renderer after the acceptance run
- Test: `Tests/RemoMouseDomainTests/ProbeStateReducerTests.swift`

**Interfaces:**
- Consumes: GameController transport, CoreHID inventory, recorder, and renderer.
- Produces: a usable local probe app and a sanitized, committed capability report.

- [ ] **Step 1: Add a failing state-transition test**

Extract a pure `ProbeStateReducer` and test this sequence:

```swift
let final = [
    ProbeAction.started,
    .gameControllerConnected,
    .eventObserved(.touch),
    .captureStopped
].reduce(ProbeState.idle, ProbeStateReducer.reduce)

#expect(final.phase == .complete)
#expect(final.observed.contains(.touch))
```

Also test failure, retry, CoreHID-only discovery, and stop-during-discovery paths.

- [ ] **Step 2: Run the reducer test and verify failure**

Run: `swift test --filter ProbeStateReducerTests`

Expected: compile failure because reducer types do not exist.

- [ ] **Step 3: Implement `ProbeModel` orchestration**

`ProbeModel` is `@MainActor @Observable`. It owns child tasks for both discovery routes and one recorder. `start()` begins GameController and CoreHID monitoring concurrently. `stop()` cancels child tasks, awaits transport shutdown, finishes the capture, renders Markdown, and publishes the report URL. `deinit` cancels tasks and never blocks the main actor.

Define `ObservedCapability` with cases `touch`, `motion`, `battery`, `gameController`, and `coreHID`. `ProbeState` stores a `Set<ObservedCapability>`, and `ProbeStateReducer.reduce(_:_:)` is a pure static function so every phase transition remains deterministic in tests.

- [ ] **Step 4: Implement the native probe window**

Use a standard SwiftUI form with these sections:

- `Connection`: GameController and CoreHID state;
- `Live Input`: current touch point, highlighted buttons, and motion values;
- `Capture Script`: the exact ordered actions below with a checkmark when each is observed;
- `Privacy`: visible statement that identifiers are redacted and raw captures remain local;
- actions: `Start Capture`, `Stop and Generate Report`, `Reveal Capture`, and `Reveal Report`.

The capture script is:

1. wake the remote;
2. move slowly left/right and up/down;
3. make four fast edge-to-edge swipes;
4. click, double-click, and click-hold for two seconds;
5. press Menu, Home, Play/Pause, Volume Up, Volume Down, and Siri once each;
6. rotate and tilt the remote on all three axes for five seconds;
7. leave the remote untouched for ten seconds;
8. stop capture.

- [ ] **Step 5: Run automated verification before hardware access**

Run:

```bash
swift test --parallel
Scripts/package-probe-app.sh debug
codesign --verify --deep --strict .build/RemoMouseProbe.app
git diff --check
```

Expected: all tests pass and the app verifies.

- [ ] **Step 6: Perform the local hardware run**

Run: `open .build/RemoMouseProbe.app`

Complete the eight-step capture script with the paired black remote. Save the `.remocapture` file only under Application Support. Copy only the generated sanitized Markdown to `docs/hardware/first-generation-siri-remote.md`. Run:

```bash
rg -n 'REMOTE-SERIAL-EXAMPLE|REMOTE-ADDRESS-EXAMPLE|/Users/example' docs/hardware
```

Expected: no matches.

- [ ] **Step 7: Turn the evidence into the next transport decision**

The generated report selects exactly one next-plan input path by observed evidence:

- GameController touch and required buttons observed: production transport uses GameController and keeps CoreHID for diagnostics.
- GameController absent but CoreHID reports observed: production transport parses the observed CoreHID report IDs through a pure decoder with recorded fixtures.
- Neither path observes input: open a blocking compatibility issue with the sanitized report and evaluate a narrowly scoped user-space IOKit adapter in a new design amendment before writing production code.

Record the selected path in the hardware-validation issue and close it only when the Markdown report is committed.

- [ ] **Step 8: Commit, push, and open the hardware-validation PR**

```bash
git add Sources/RemoMouseProbe Tests docs/hardware/first-generation-siri-remote.md
git commit -m "Validate first-generation Siri Remote"
git push -u origin codex/hardware-validation
```

Open a draft PR after the first push. Mark it ready only when local hardware evidence and `CI` pass. Squash-merge after resolving every conversation, then delete the branch.

---

## Verification Checklist

- [ ] `swift test --parallel` passes locally.
- [ ] `Scripts/package-probe-app.sh debug` creates a launchable app bundle.
- [ ] `codesign --verify --deep --strict .build/RemoMouseProbe.app` exits zero.
- [ ] The probe observes at least one valid input route or records a reproducible compatibility failure.
- [ ] The committed Markdown contains no raw identifiers or paths.
- [ ] GitHub Actions `CI` passes on the pull request.
- [ ] The hardware-validation issue contains the generated capability summary and the chosen production transport path.

## Subsequent Plans

The generated hardware report is a required input to four separate implementation plans: pointer foundation, profiles and recovery, Tahoe product experience, and signed release automation. Keeping those plans separate prevents guessed protocol details from becoming production architecture and gives each milestone an independently testable pull request boundary.
