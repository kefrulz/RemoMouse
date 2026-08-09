# RemoMouse Product and Technical Design

**Date:** 2026-08-09  
**Status:** Approved for implementation planning  
**Target:** Personal installation on an M2 MacBook Air running macOS Tahoe 26.5.1  
**Primary hardware:** First-generation black Siri Remote / Apple TV Remote (A1513 or A1962 family)

## 1. Product Summary

RemoMouse is a native macOS menu-bar utility that turns a paired first-generation Siri Remote into a precise system pointer and a compact, app-aware controller. It runs locally, reconnects automatically, starts with macOS when requested, and follows macOS Tahoe's native design and interaction conventions.

The default experience is deliberately simple: pair the remote in System Settings, open RemoMouse, grant Bluetooth and Accessibility permissions, calibrate the touch surface, and begin controlling the Mac. Desktop apps use a pointer-oriented profile. Designated games and emulators use controller mappings. The user can override the active mode from the menu bar at any time.

## 2. Goals

- Provide precise, low-latency pointer movement from the remote's glass touch surface.
- Support primary click, secondary click, double-click, dragging, vertical and horizontal scrolling, media actions, system actions, and configurable shortcuts.
- Detect the active application and switch profiles without interrupting input.
- Use every input the connected first-generation remote exposes reliably, including motion data when available.
- Recover safely from remote sleep, Bluetooth interruption, Mac sleep, application restart, and permission changes.
- Present a polished, accessible macOS Tahoe interface built from native SwiftUI and AppKit components.
- Store all preferences and diagnostics locally, with no account, telemetry, cloud service, or network dependency.
- Produce a signed personal-use `.app` with clear installation, permission, pairing, and recovery guidance.

## 3. Non-Goals and Hardware Boundaries

- RemoMouse does not control an Apple TV while the remote is paired to the Mac.
- RemoMouse does not promise access to infrared transmission, HDMI-CEC behavior, or Apple TV volume control.
- RemoMouse does not promise access to the remote's microphones or proprietary Siri audio channel. If the Siri button is exposed as an input, it can trigger a Mac action such as Spotlight or Dictation.
- The remote is not presented as a replacement for a modern multi-button Xbox or PlayStation controller. Controller mode targets simple games, emulators, presentations, and app-specific shortcuts.
- Mac App Store distribution is not an initial goal. The app is optimized for reliable personal installation and may use lower-level APIs that are unsuitable for sandboxed distribution.
- A custom kernel extension or DriverKit driver is outside the initial scope. The app remains a user-space process unless hardware validation proves that no reliable user-space path exists.

## 4. Feasibility and API Strategy

Apple's GameController framework defines first-generation Siri Remote product categories and the `GCMicroGamepad` profile. In the current environment, however, the paired remote appears in macOS as a generic Bluetooth Low Energy device named by serial number and does not enumerate through a simple GameController discovery probe. The implementation therefore uses a layered adapter strategy:

1. Prefer public GameController APIs when the remote enumerates through them.
2. Fall back to a dedicated user-space Bluetooth/HID adapter for the connected remote.
3. Normalize both sources behind the same internal event interface.
4. Keep low-level protocol knowledge isolated so macOS updates do not affect the profile engine, pointer engine, or interface.

Hardware validation is the first implementation milestone. It must determine the accessible services, reports, touch coordinates, buttons, battery state, and motion samples on the user's exact remote before the polished interface is completed.

## 5. Architecture

### 5.1 Application Shell

A native Swift application provides an `NSStatusItem` menu-bar presence, a compact SwiftUI popover, and a standard Settings window. It owns application lifecycle, launch-at-login behavior, commands, permission presentation, and dependency assembly. The app runs as a menu-bar utility without a persistent Dock icon during normal use; opening Settings creates a normal app window and activation behavior.

### 5.2 Remote Transport

`RemoteTransport` is the sole interface between hardware-specific adapters and the rest of the app. It publishes:

- connection and sleep state;
- stable, redacted device identity;
- touch samples with timestamps and contact state;
- physical button transitions;
- motion samples when available;
- battery state when available;
- transport diagnostics and recoverable errors.

Concrete adapters include `GameControllerRemoteTransport` and `RawRemoteTransport`. Only one adapter owns a device at a time. Adapter selection suppresses duplicate input if Tahoe exposes the same remote through more than one route.

### 5.3 Input Interpreter

The interpreter converts hardware events into device-independent events. It performs coordinate normalization, orientation correction, jitter rejection, dead-zone handling, timestamp-aware smoothing, velocity calculation, gesture recognition, click sequencing, and stuck-state recovery. It never emits macOS events directly.

### 5.4 Profile Engine

The profile engine selects one immutable mapping snapshot for each interpreted event. Selection priority is:

1. temporary manual override;
2. matching frontmost-application profile;
3. Desktop default profile.

Profile changes release any held output before activating the new mapping. Profiles persist locally and include pointer parameters, scrolling behavior, button actions, motion assignments, and mode.

### 5.5 Output Engine

The output engine converts mapped actions into macOS input. CoreGraphics event posting handles pointer, click, drag, scroll, and keyboard events. Native media and workspace APIs are preferred for media and system actions where available. Accessibility permission gates event generation. Output is serialized on a dedicated queue so press/release ordering is deterministic.

Virtual controller output through CoreHID is an optional extension after pointer and keyboard/mouse output are proven stable. The first controller milestone may use keyboard/mouse mappings for games and emulators. Virtual controller support must not delay the core desktop experience.

### 5.6 Permission Coordinator

The coordinator observes Bluetooth and Accessibility authorization, provides concise explanations, requests access only in response to user action, links to the relevant System Settings pane, and updates live when permission changes. Input generation remains paused until required access is granted.

### 5.7 Persistence and Diagnostics

Preferences and profiles are stored locally using versioned, Codable models. Sensitive device identifiers are stored only when needed to recognize the paired remote. Exported diagnostics replace serial numbers, Bluetooth addresses, usernames, and home-directory paths with redacted values. No diagnostics leave the Mac automatically.

## 6. Input Data Flow

Each input follows one bounded pipeline:

`Bluetooth or HID report -> normalized remote event -> filtering and gesture recognition -> active profile mapping -> macOS output event`

The transport timestamps samples as close to receipt as possible. UI rendering subscribes to derived state and never sits on the input path. The high-priority input queue may publish connection and visualization updates to the main actor, but main-actor work cannot block report processing or event output.

## 7. Default Interaction Model

### 7.1 Desktop Profile

| Remote input | Default Mac action |
| --- | --- |
| Touch-surface movement | Relative pointer movement with adaptive acceleration |
| Physical touch-surface click | Primary click |
| Click, hold, and move | Drag |
| Two clicks within the macOS interval | Double-click |
| Right-edge movement | Vertical scrolling with optional momentum |
| Bottom-edge movement | Horizontal scrolling |
| Menu, short press | Secondary click |
| Menu, long press | Escape |
| Home/TV, short press | Mission Control |
| Home/TV, long press | Application switcher |
| Play/Pause | System media play/pause |
| Volume Up/Down | Mac system volume when button events are exposed |
| Siri, short press | Spotlight when button events are exposed |
| Siri, long press | macOS Dictation when available and configured |

The app respects the system double-click interval. A disconnect, profile switch, pause, or app termination releases held mouse and keyboard state.

Pointer settings include speed, acceleration curve, smoothing, scroll speed, natural scrolling, dead zone, and a configurable temporary precision action. Slow touch movement emphasizes pixel-level control; faster motion traverses a large or multi-display desktop. The first sample after contact establishes an origin and never moves the cursor, preventing contact jumps.

Edge scrolling activates only inside a configurable edge region and after directional intent is established. It must not engage during an ordinary pointer gesture that happens to begin near an edge. Scroll momentum is cancelable immediately by new contact or an opposite gesture.

### 7.2 Controller Profile

- The touch surface acts as an analog directional pad.
- The touch click is the primary action.
- Play/Pause and Menu provide secondary action and back by default.
- Remaining exposed buttons are assignable per application.
- Motion samples may map to axes or actions when available.
- A configurable Home-button gesture toggles Desktop and Controller modes without opening the interface.

The initial controller implementation outputs configurable keyboard and mouse actions. A later implementation step may expose a virtual game controller through CoreHID if testing on the target Mac confirms stable behavior and meaningful compatibility benefits.

### 7.3 Motion Input

Motion does not affect the desktop pointer by default because handheld drift undermines precision. Optional presentation and game profiles can enable gyroscope or accelerometer input with calibration, recentering, dead zones, and a hold-to-enable action. Loss of motion samples cannot interrupt button or touch input.

## 8. Connection and Recovery Model

Connection follows explicit states:

- `unavailable`: Bluetooth is off, authorization is denied, or no compatible remote is known;
- `discovering`: the app is looking for the remembered or compatible remote;
- `connecting`: a transport is establishing access;
- `ready`: input reports are arriving and output may be generated;
- `sleeping`: the paired remote is known but idle or no reports have arrived within the sleep threshold;
- `recovering`: the transport failed and is retrying with bounded backoff.

The app reconnects automatically after a remote button wakes the device. Recovery retries quickly for transient interruptions, then backs off to avoid battery or CPU waste. A successful report resets backoff. Bluetooth toggles, Mac sleep/wake, screen lock/unlock, display changes, and application restart trigger explicit state reevaluation.

Safety rules:

- release all generated button and key states when leaving `ready`;
- cancel drag and momentum on disconnect or pause;
- discard implausible coordinate jumps and stale reports;
- ignore devices that do not match the remembered identity and expected capability signature;
- stop all output immediately when the user pauses RemoMouse;
- make the global pause/resume shortcut configurable and collision-aware.

## 9. User Experience

### 9.1 Menu-Bar Popover

The menu-bar item uses an original remote-oriented symbol treatment consistent with SF Symbols. It communicates connected, disconnected, paused, and low-battery states without relying on color alone.

The popover provides:

- remote name and connection state;
- battery level when available;
- active Desktop or Controller mode;
- active application profile;
- one prominent Enable/Pause control;
- quick mode override;
- buttons for Settings, Diagnostics, and Quit.

An accurate original illustration of the black first-generation Siri Remote can highlight live touch and button activity. The illustration must be independently drawn for the app and must not copy restricted Apple production artwork.

### 9.2 Settings Window

The Settings window uses standard macOS navigation and contains:

- **General:** launch at login, menu-bar behavior, update/recovery information;
- **Pointer:** live test area, speed, acceleration, smoothing, precision, and display behavior;
- **Buttons & Gestures:** visual mapping editor, edge scrolling, long-press actions, and reset to defaults;
- **Profiles:** application-specific rules, mode, mappings, duplication, and deletion;
- **Diagnostics:** permissions, transport, last input time, reconnect action, redacted export, and troubleshooting.

Mapping changes take effect immediately and provide Undo while the Settings window remains open. Destructive reset actions require confirmation.

### 9.3 First-Run Setup

The setup flow contains only the necessary steps:

1. welcome and compatible-remote explanation;
2. remote detection and wake guidance;
3. Bluetooth authorization;
4. Accessibility authorization;
5. live pointer calibration and a short click/scroll test;
6. completion with optional launch-at-login selection.

The flow preserves progress across restarts and resumes at the first incomplete requirement. Pairing remains a System Settings operation; RemoMouse explains the correct action and detects completion automatically.

### 9.4 Tahoe Design Language

The interface follows Apple's current Human Interface Guidelines and macOS design resources:

- native SwiftUI and AppKit controls receive Tahoe appearance automatically;
- Liquid Glass is used for navigation and floating functional surfaces, not as decoration on every panel;
- standard macOS typography, spacing, focus rings, toolbars, sidebars, menus, and command placement are preferred over custom replicas;
- SF Symbols provide interface icons where licensing and semantic fit allow;
- the app icon is an original layered design prepared for Tahoe's icon system;
- light, dark, increased-contrast, reduced-transparency, and reduced-motion settings are respected;
- color is never the only status signal;
- every control has keyboard navigation, VoiceOver labels, help text where needed, and adequate hit targets.

Apple Design Resources guide proportions and mockups; production UI is implemented with native controls rather than pasted template artwork.

## 10. Error Handling

Errors are classified as actionable, transient, or diagnostic:

- Actionable errors identify a user step, such as enabling Bluetooth, granting Accessibility, waking the remote, or repairing the device.
- Transient transport failures retry silently and update the compact connection state without repeated alerts.
- Protocol or compatibility failures pause output, preserve diagnostics, and present a single clear recovery path.

The app never reports a remote as ready until it has received a valid input report. It never claims a hardware capability until that capability has been observed. Missing optional capabilities hide or disable their mapping controls with an explanation.

## 11. Testing Strategy

### 11.1 Automated Tests

- Unit tests cover coordinate normalization, orientation, dead zones, acceleration curves, smoothing, edge intent, momentum, gesture timing, click sequencing, profile priority, connection transitions, retry backoff, and forced release behavior.
- Recorded-input replay tests feed sanitized real hardware sessions into the interpreter and assert deterministic mapped events.
- Integration tests validate pointer, click, drag, scroll, keyboard, media, and system-action emission where macOS permits test observation.
- Persistence tests cover schema migration, corrupt data recovery, defaults, profile duplication, and redaction.
- UI tests cover setup progression, permission-state changes through injected test state, mapping edits, Undo, reset confirmation, and diagnostics export.

### 11.2 Hardware and Manual Tests

Tests on the target M2 MacBook Air and first-generation Siri Remote cover:

- initial connection and capability detection;
- remote sleep and wake;
- Bluetooth off/on;
- Mac sleep/wake and lock/unlock;
- application restart and unexpected termination during a drag;
- Accessibility permission removal and restoration;
- slow pixel-level movement and fast full-screen travel;
- double-click, click-drag, edge scroll, momentum cancelation, and contact-jump prevention;
- Mission Control, application switching, full-screen apps, Spaces, and multiple display configurations when available;
- per-app profile switching during held and idle input;
- an extended session checking battery impact, CPU usage, memory growth, stuck state, and reconnect stability;
- light/dark mode, increased contrast, reduced transparency, reduced motion, VoiceOver, and keyboard-only navigation.

## 12. Acceptance Criteria

The initial release is complete when:

- the paired first-generation remote reconnects reliably after ordinary sleep and wake cycles;
- touch input produces controllable pointer motion with no movement on first contact and no unexplained jumps;
- primary click, double-click, drag, secondary click, and scrolling work consistently;
- every exposed button can be mapped, and missing hardware capabilities are represented honestly;
- Desktop and application profiles switch without duplicate or stuck events;
- pausing or losing the remote releases all held output immediately;
- the menu-bar popover, Settings window, and first-run setup are polished on macOS Tahoe and pass the specified accessibility checks;
- idle resource usage is appropriate for an always-running menu-bar utility;
- no network traffic or telemetry occurs;
- a signed personal-use app, README, installation guide, and troubleshooting/diagnostic workflow are provided;
- automated tests pass and the manual hardware test matrix has no unresolved critical failures.

## 13. Implementation Order

1. Hardware capability probe and sanitized report capture.
2. Transport abstraction and first-generation remote adapter.
3. Deterministic input interpreter with recorded replay fixtures.
4. Pointer and output engine with safety release behavior.
5. Desktop defaults, calibration, and permission workflow.
6. Connection recovery and sleep/wake hardening.
7. Profiles and configurable mappings.
8. Menu-bar popover, Settings, onboarding, and Tahoe visual polish.
9. Optional motion and virtual-controller enhancements that pass hardware validation.
10. Full verification, signing, documentation, and packaging.

## 14. GitHub Delivery Model

GitHub is the project's source of truth from the first implementation step. The local checkout remains synchronized with a private `kefrulz/RemoMouse` repository during development. The repository can become public only after the user explicitly approves publication and the licensing, security, documentation, and release checklist is complete.

### 14.1 Repository Standards

The repository contains:

- a concise `README.md` with product status, compatibility, installation, permissions, development, and troubleshooting sections;
- `LICENSE` after the user selects the intended license and before any public release;
- `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, and `SECURITY.md` before accepting public contributions;
- issue forms for bugs, hardware compatibility reports, and feature requests;
- a pull-request template with summary, linked issue, test evidence, hardware impact, accessibility impact, and checklist;
- `CODEOWNERS`, ownership permitting;
- architecture decisions under `docs/decisions/` for durable technical choices;
- product specifications and implementation plans under `docs/superpowers/`;
- source, tests, fixtures, scripts, and Xcode project or Swift package files in predictable top-level directories;
- no generated build products, user-specific Xcode data, signing credentials, provisioning profiles, captured identifiers, or unredacted hardware traces.

Repository metadata includes a clear description, appropriate topics, issue tracking, and releases. Discussions, sponsorship, wiki, and other features remain disabled unless they serve an identified need.

### 14.2 Branch and Pull-Request Workflow

- `main` is always releasable and receives changes through focused pull requests after repository bootstrap.
- Work branches use the `codex/` prefix followed by a short issue-oriented description.
- Each implementation slice has a GitHub issue with acceptance criteria and belongs to the relevant milestone.
- Commits are small, imperative, and scoped to one coherent change.
- Pull requests link their issue, explain the design impact, include test evidence, and remain draft until their acceptance criteria pass.
- Squash merging keeps `main` linear while preserving the PR discussion as project history.
- Direct pushes, force pushes, and branch deletion on `main` are blocked once the initial CI check has run and can be selected as a required status check.

For a one-person repository, the `main` ruleset requires a pull request, successful required checks, resolved conversations, and linear history, but does not require an impossible second-person approval. Administrative bypass is reserved for recovery and is not the normal workflow.

### 14.3 Issues, Milestones, and Planning

The approved specification becomes the basis for an initial milestone. Implementation-plan tasks become focused GitHub issues with dependencies and verifiable acceptance criteria. Labels remain intentionally small and orthogonal: type, area, priority, and state are represented only when GitHub's native fields do not already express them.

The initial milestone sequence is:

1. Hardware Validation;
2. Pointer Foundation;
3. Profiles and Reliability;
4. Tahoe Product Experience;
5. First Signed Release.

Project-board automation is optional. Issues and milestones are sufficient until cross-cutting work makes a board materially clearer.

### 14.4 Continuous Integration

GitHub Actions runs on pull requests, pushes to `main`, and manual dispatch. Workflows use least-privilege `GITHUB_TOKEN` permissions, pinned major or commit versions for third-party actions, concurrency cancellation for superseded branch runs, explicit timeouts, and dependency caching only when measurement justifies it.

The required `CI` workflow performs:

- repository hygiene and forbidden-file checks;
- Swift formatting and lint checks once their configuration is introduced;
- a clean Debug build with the Xcode version selected by the project;
- unit and integration tests that do not require physical hardware;
- result-bundle and diagnostic-log upload on failure;
- release-build compilation without distribution signing.

Hardware tests remain a documented manual check because GitHub-hosted runners cannot access the paired Siri Remote or the user's Accessibility permission environment. Recorded, sanitized input fixtures provide deterministic CI coverage for the hardware-independent pipeline.

The workflow selects a GitHub-hosted macOS image that supports the repository's checked-in Xcode version. The exact runner label is verified against GitHub's current runner-image inventory during implementation rather than hard-coded prematurely in this design.

### 14.5 Releases and Supply-Chain Safety

Release creation is tag-driven and initially manual-dispatch guarded. A release workflow:

1. verifies the tag and clean version metadata;
2. rebuilds and reruns all automated tests;
3. archives the app;
4. signs with a Developer ID certificate supplied through GitHub environments and encrypted secrets;
5. submits for Apple notarization and staples the ticket;
6. packages the app in a versioned ZIP or DMG;
7. generates checksums and release notes;
8. uploads immutable workflow artifacts and a draft GitHub Release;
9. adds artifact provenance attestation where the repository plan and GitHub feature availability support it;
10. requires user review before publishing the release.

No certificate, private key, App Store Connect key, Apple account password, remote identifier, or unredacted diagnostic data is committed. Release secrets receive access only in the protected release environment and only in the job that needs them.

### 14.6 Dependency and Security Maintenance

The native app minimizes third-party dependencies. Any added package requires a license, maintenance, privacy, binary-artifact, and necessity review. Dependabot is enabled only for package ecosystems actually present. CodeQL or equivalent static analysis is added if it supports the Swift/Objective-C mix meaningfully; security theater that produces no useful signal is avoided.

GitHub secret scanning and dependency alerts are enabled where available. `SECURITY.md` provides private vulnerability-reporting guidance before the repository becomes public.

## 15. Design References

- Apple Human Interface Guidelines for macOS, materials, accessibility, menus, settings, and input.
- Apple Liquid Glass design and framework guidance for macOS Tahoe.
- Apple Design Resources and SF Symbols for layout guidance and system-consistent iconography.
- Apple GameController documentation, including Siri Remote product categories and `GCMicroGamepad`.
- Apple CoreHID and CoreGraphics documentation for HID interaction and event generation.
- Open-source macOS controller and HID projects are used only as protocol and architecture research references; code is reused only when its license is compatible and attribution requirements are satisfied.
- GitHub documentation for repository rulesets, required status checks, standardized pull requests, Actions security, artifact attestations, and release management.
