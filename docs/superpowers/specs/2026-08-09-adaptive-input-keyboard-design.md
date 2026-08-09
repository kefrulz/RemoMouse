# Adaptive Input and Smart Keyboard Design

## Goal

Make the first-generation Siri Remote wake reliably, provide precise contact-aware pointer and trackpad-style scrolling, and present a native on-screen keyboard automatically when a macOS text field receives focus.

## Release sequence

The work ships in two live-testable checkpoints on one feature branch:

1. touch-session recovery plus adaptive pointer and scroll processing;
2. the focus-aware keyboard overlay built on the verified input foundation.

Each checkpoint must pass the full automated suite, produce a release bundle, preserve held-button safety, and be installed locally for hardware feedback before the next checkpoint begins.

## Confirmed reconnect failure

The button HID interface continues reporting after the remote wakes, while pointer input remains unavailable. The current model stores one Boolean after `MTDeviceStart` succeeds and clears it only when the consumer HID interface is removed. macOS can leave that interface enumerated while the private MultitouchSupport stream sleeps. A later button report calls `startTouchIfNeeded`, but the stale Boolean prevents any touch health check or restart.

The fix treats button availability and touch-stream liveness as separate states. Button input must remain available while touch recovery runs.

## Touch-session supervision

`SiriRemoteTouchSessionSupervisor` is a pure state machine driven by monotonic timestamps. It receives button activity, touch frames, successful starts, failed starts, and timer ticks. It produces only explicit actions: no action, ensure running, restart the retained session, or re-enumerate devices.

A button event following at least two seconds without a touch frame is a wake hint. The supervisor requests one immediate touch health check. If no new touch frame arrives, it retries after 250, 750, and 1,500 milliseconds. A new touch frame cancels the retry sequence. Four failed attempts leave buttons active, show a recoverable touch-unavailable status, and permit the next user wake event to begin a new bounded cycle.

The C bridge retains only successfully started first-generation Siri Remote devices. It dynamically resolves `MTDeviceIsRunning`, `MTDeviceStop`, `MTDeviceStart`, and the existing registration APIs. Recovery follows this order on a dedicated serial queue:

1. inspect retained matching devices;
2. start a retained device that reports stopped without registering a second callback;
3. for a stale running device, stop it, wait until `MTDeviceIsRunning` becomes false within a 250-millisecond bound, then start it with its existing callback;
4. if the retained device is invalid or restart fails, create a fresh device list, register each newly matching remote once, and retain only successful starts.

Disconnect, pause, mode change, app termination, and recovery start release held mouse state and cancel momentum. Mac workspace wake also triggers the same bounded health cycle. No remote identifier is logged.

## Complete touch samples

The bridge currently discards useful fields already supplied by MultitouchSupport. `SiriRemoteMultitouchSample` gains:

- the framework timestamp;
- normalized position and velocity;
- pressure;
- major and minor contact axes;
- density;
- contact count and state.

No field is persisted. Invalid non-finite values and implausible coordinate jumps are rejected before filtering.

## Adaptive pointer processing

`SiriRemotePointerFilter` is a pure value type. A new contact establishes a baseline and a contact-size baseline. Each subsequent sample produces a fractional pointer delta or no output.

The filter combines:

- timestamp-aware adaptive low-pass filtering: strong smoothing for slow jitter and progressively lower smoothing for deliberate movement;
- a contact-size dead zone derived from the major/minor ellipse, so a flattened thumb suppresses more tremor than a small fingertip;
- bounded velocity gain, with near-unity gain for targeting and higher gain only for fast travel;
- fractional-pixel accumulation so small deliberate motion is not discarded;
- a 120-millisecond click anchor that continues updating the baseline, followed by deliberate drag output without a cursor jump;
- reset on contact end, timestamp gaps above 100 milliseconds, mode change, pause, disconnect, or recovery.

Contact size changes gain only within a narrow tested range. A large thumb must not make the pointer feel stuck, and a small fingertip must not amplify noise.

## Trackpad-style scrolling

The existing right-edge and two-finger gesture rules remain. Right-edge contacts stay pending until vertical or horizontal intent locks for the full contact. Two-finger and explicit Scroll mode support both axes.

`SiriRemoteScrollFilter` gains touch-shape and timestamp input. It uses contact-area-adaptive jitter rejection, an axis-confidence window, filtered physical velocity, and fractional pixel accumulation. Slow movement emits precise continuous pixel deltas. Faster movement increases gain within a fixed bound. Reversing direction clears residual velocity and cancels momentum immediately.

Core Graphics output preserves a native gesture sequence:

- continuous pixel events;
- scroll phase began, changed, and ended;
- momentum phase began, changed, and ended;
- measured elapsed time rather than nominal timer intervals;
- a maximum momentum lifetime of 650 milliseconds;
- system natural-scroll direction read from the global scrolling preference.

A click, new contact, pause, disconnect, recovery, mode change, or keyboard appearance ends the active gesture exactly once.

## Smart keyboard activation

`FocusedTextObserver` watches the frontmost application with `AXObserver` and `kAXFocusedUIElementChangedNotification`. It also refreshes observation when the active application changes. The keyboard appears only when the focused accessibility element is editable and has a supported role or subrole, including text fields, text areas, search fields, web text controls, and numeric fields.

The overlay does not appear for RemoMouse itself, noneditable labels, terminal raw-input surfaces that reject accessibility text semantics, or transient focus changes shorter than 120 milliseconds. It dismisses when focus leaves an editable element, the user presses Home, RemoMouse pauses, or the active application exits.

Secure text fields may show a basic keyboard but disable suggestions, typed-context retention, and diagnostics. RemoMouse never reads the secure field value.

## Keyboard window and appearance

`KeyboardOverlayController` owns one borderless, nonactivating `NSPanel` at the screen-saver window level only while needed. The panel does not become the key window, so the target field retains focus. It is placed above or below the focused field using AX position and size, constrained to the visible frame of the containing display, and animates with a short reduce-motion-aware transition.

The visual language uses system materials, semantic colors, SF Symbols, rounded key caps, native typography, high contrast, and generous spacing. It supports light, dark, increased-contrast, and reduced-transparency modes. There is no copied Apple artwork.

## Keyboard interaction

The primary interaction is hybrid:

- the remote touch surface moves the pointer across keys;
- touch click activates the hovered key;
- a stationary physical click in the outer 20 percent of the touch surface moves a visible focus ring in that direction, while a center click activates the focused or hovered key;
- Menu sends Backspace and repeats after the system key-repeat delay;
- Play/Pause toggles Shift, with double activation toggling Caps Lock;
- Home dismisses the keyboard without changing the text field;
- two-finger or right-edge scrolling moves through suggestions or alternate-key rows instead of scrolling the application beneath the panel.

When the pointer is inside the keyboard panel, RemoMouse routes click and scroll intent to keyboard hit testing rather than reposting it to the application. Pointer movement remains visible and bounded to the current display.

The key layout follows the active macOS input source through Text Input Source Services and maps displayed labels to real virtual key codes. Email, URL, and numeric accessibility metadata select compact contextual rows. Long press reveals local alternate characters. Suggestions use `NSSpellChecker` and only the word fragment typed through the overlay during the current focus session. Context is cleared when focus changes and never leaves the Mac.

The menu-bar popover also provides Show Keyboard and Hide Keyboard commands as a fallback for applications whose accessibility trees do not identify their custom editor correctly.

## Event architecture

- `SiriRemoteHIDMonitor` supplies button wake hints.
- `SiriRemoteMultitouchMonitor` supplies complete touch samples and touch heartbeat events.
- `SiriRemoteTouchSessionSupervisor` owns recovery timing and actions.
- `SiriRemotePointerFilter` and `SiriRemoteScrollFilter` transform touch samples without posting events.
- `PointerController` remains the sole Core Graphics mouse and scroll output owner.
- `FocusedTextObserver` reports editable focus context.
- `KeyboardOverlayController` owns window placement, key hit testing, and overlay state.
- `KeyboardEventController` emits keyboard events to the still-focused target application.
- `RemoMouseModel` coordinates modes, health state, keyboard visibility, and safe cancellation.

No transport owns UI state, and no UI component decodes hardware.

## Air Pointer boundary

Air Pointer remains unavailable. The controlled first-generation Siri Remote trace delivered zero usable motion reports through validated user-space routes. The compatibility investigation may continue, but no motion-driven cursor mode appears until two real changing axes, cadence, range, and a stable neutral region are measured on target hardware.

## Testing

Automated tests cover:

- wake hint, touch heartbeat, bounded retry, cancellation, and exhausted recovery state;
- complete touch-field conversion and invalid-value rejection;
- contact-size jitter suppression, fingertip precision, slow targeting, fast travel, timestamp gaps, and click-to-drag continuity;
- slow scroll, fast scroll, contact-size wobble rejection, axis locking, reversal, natural direction, phase ordering, and momentum cancellation;
- editable and noneditable AX role classification, secure-field policy, delayed activation, focus changes, and app termination;
- keyboard layout mapping, contextual rows, shift/caps state, repeat timing, hit testing, secure-field context clearing, and target-focus preservation;
- forced mouse-up and scroll-end output on every recovery and dismissal path.

Manual hardware checks cover ten idle/wake cycles, Bluetooth off/on, Mac sleep/wake, pointer targeting, long travel, click and drag, right-edge and two-finger scroll, opposite-direction cancellation, multi-display placement, common native and web text fields, secure fields, keyboard dismissal, and Accessibility revocation/restoration.

## Release criteria

The update is ready to publish only when:

- ten consecutive idle/wake cycles restore pointer input without relaunching;
- buttons remain responsive during every touch recovery attempt;
- no duplicate touch callbacks or repeated mouse events occur;
- pointer and scroll filters pass deterministic fixtures for small and large contact patches;
- the keyboard never steals text-field focus and never reads secure values;
- all automated tests, release packaging, signature verification, privacy scans, and GitHub Actions pass;
- the installed local checkpoint has been exercised with the paired remote.

## References

- [Apple AX notification overview](https://developer.apple.com/documentation/applicationservices/axnotificationconstants_h)
- [Apple `AXObserverCreate`](https://developer.apple.com/documentation/applicationservices/1460133-axobservercreate)
- [Apple scroll momentum phase](https://developer.apple.com/documentation/appkit/nsevent/momentumphase)
- [Open-source MultitouchSupport declarations](https://gist.github.com/fiveNinePlusR/bf5330a9626cd37af9ce2186bbce83e0)
