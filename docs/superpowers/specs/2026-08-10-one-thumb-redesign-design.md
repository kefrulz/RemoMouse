# RemoMouse One-Thumb Experience Redesign

**Date:** 2026-08-10

**Status:** Approved direction; awaiting written-spec review

**Target hardware:** First-generation black Siri Remote held in the right hand

**Primary constraint:** Every essential pointer action must work comfortably with one thumb

## Product outcome

RemoMouse should feel like a small handheld macOS trackpad, not a remote that happens to move a cursor. A user must be able to aim, click, double-click, drag, and scroll without changing grip, looking at the remote, remembering a mode, or using a second finger. Slow movement must be precise enough for small controls; a faster sweep must cross a laptop display without repeated swipes.

The redesign covers both the input experience and the application interface. It replaces overlapping pointer, edge-scroll, click-freeze, and mode heuristics with one deterministic touch-session interpreter. It also separates everyday controls from diagnostics in a native macOS Settings experience.

## Ergonomic principles

- Optimize for the natural arc of a right thumb while the remote rests securely in the palm.
- Keep the central and left portions of the glass surface available for unconstrained pointing.
- Put scrolling under the thumb's approach side without requiring a grip change.
- Treat physical touch-surface press as the primary click. Tap-to-click is optional and disabled by default.
- Never move the pointer merely because the thumb landed, pressed harder, changed contact shape, or lifted.
- Prefer stable intent for the lifetime of a contact over switching behavior midway through a gesture.
- Make expert behavior immediate while teaching invisible gesture regions through setup and live previews.

## Unified touch-session model

`SiriRemoteTouchSessionInterpreter` owns one contact from initial touch through release. It receives timestamped position, velocity, contact area, touch count, and physical-button transitions. It emits device-independent intents rather than macOS events:

- pointer delta;
- primary-button down or up;
- drag delta;
- scroll begin, change, or end;
- scroll momentum;
- canceled session.

The session has explicit states: `resting`, `aiming`, `scrollPending`, `scrolling`, `pressed`, `dragging`, and `ended`. A session may make only the transitions defined below. It cannot change from ordinary aiming to scrolling after pointer intent locks, and it cannot change from scrolling to dragging until the current contact ends.

The first valid contact sample establishes an origin and emits nothing. Timestamp gaps, implausible coordinate jumps, transport recovery, pause, mode change, keyboard presentation, or remote sleep cancel the session and safely end held mouse or scroll output.

## Pointer movement

Pointer intent begins immediately outside the scroll rail. Inside the rail, it begins after horizontal or inward movement establishes pointer intent. Once pointer intent locks, the entire remaining contact is pointer movement even if the thumb crosses the rail.

Movement filtering is timestamp-aware and contact-area-aware:

- very small stationary variation is rejected with a dead zone that grows only slightly with contact area;
- slow movement uses low gain and minimal smoothing for small-target accuracy;
- medium movement uses a continuous acceleration curve;
- fast movement uses bounded gain for full-screen travel;
- smoothing decreases as deliberate velocity rises, preventing lag during fast movement;
- direction reversal clears residual filtered velocity immediately;
- long sample gaps reset the baseline rather than creating a jump.

Filtering operates on fractional values until Core Graphics output. Subpixel residuals accumulate so deliberate slow movement is not lost. Pointer output uses the correct display coordinate space and supports multi-display layouts without assuming the primary screen height.

## Precise physical clicking and dragging

Physical click remains responsive: mouse-down is posted immediately at the pointer's anchored location. The interpreter freezes pointer output during the short mechanical compression phase while continuing to update its internal touch baseline. Contact-area growth alone never counts as motion.

A pressed session becomes a drag only when both conditions are met:

1. cumulative intentional travel exceeds a contact-area-adjusted threshold; and
2. the movement persists beyond the mechanical click transient or has clearly high velocity.

When drag begins, accumulated intentional movement is introduced over a few frames instead of as one jump. Further movement posts `leftMouseDragged`, not `mouseMoved`. Releasing posts mouse-up exactly once. A press and release that never entered dragging is a click at the anchored point. A second click follows the system double-click interval and distance, including the correct click-state field on down and up events.

Clicking during a pending or active scroll cancels scroll output, anchors the pointer, and performs a primary click. This prevents the scroll rail from making controls near the screen pointer difficult to activate.

Tap-to-click is an optional setting. When enabled, it requires a short contact, low total travel, no scroll lock, and no physical click. Tap-to-drag is not included because it creates ambiguity on the small surface.

## One-thumb scrolling

The outer right portion of the surface is the smart thumb rail. Its default width is 18 percent and calibration may tune it within a bounded 14–24 percent range.

A contact beginning in the rail enters `scrollPending`. The pending state emits neither pointer nor scroll output until one intent becomes clear:

- predominantly vertical travel locks to vertical scrolling;
- predominantly horizontal or inward travel locks to ordinary pointer movement;
- ambiguous travel beyond a bounded distance resolves to pointer movement;
- a short stationary contact followed by physical click remains a normal click.

After scroll lock, the whole surface becomes usable for that scroll contact, so the thumb may drift inward naturally. Horizontal noise is suppressed after vertical lock. Slow thumb travel produces precise pixel scrolling. Faster travel uses bounded acceleration. Output follows the macOS natural-scroll preference and includes correct `began`, `changed`, and `ended` phases.

A deliberate release flick may start momentum. Momentum uses measured terminal velocity, exponential decay, fractional-pixel accumulation, and a short maximum lifetime. New contact, click, reversal, pause, disconnect, mode change, or keyboard appearance cancels it immediately and emits one momentum end event.

Two-finger scrolling remains supported as an optional compatibility gesture, but onboarding and default help never require it. Explicit Scroll mode remains available only as an accessibility fallback and is not part of the normal workflow.

## Guided personal calibration

First run and Settings provide a one-minute calibration made of real tasks rather than technical sliders:

1. place and lift the thumb several times to measure stationary contact variation and contact-area range;
2. acquire small targets to tune low-speed gain and dead zone;
3. sweep between distant targets to tune acceleration without changing maximum safety bounds;
4. click small targets to measure mechanical compression and set the click-stability window;
5. drag one object to confirm drag threshold and accumulated-motion release;
6. scroll a card slowly and flick it to tune rail width, scroll gain, and momentum.

Calibration stores a versioned ergonomic profile locally. It never changes behavior during a gesture. The user may rerun individual sections, compare against defaults, undo changes while Settings is open, or reset everything.

Advanced numeric controls remain available, but the main UI uses semantic presets such as Precise, Balanced, and Fast. Balanced is the default generated by calibration.

## Application redesign

### Menu-bar popover

The popover is a calm status and quick-control surface, not a diagnostics panel. It contains:

- a compact remote header with Connected, Sleeping, Recovering, Paused, or Needs Permission state;
- one prominent Enable/Pause control;
- the active interaction profile;
- a compact pointer-speed control with a reset affordance;
- Show Keyboard when relevant;
- Settings and Quit commands.

Motion capture, raw report counts, engineering status strings, and troubleshooting details move to Diagnostics. Connection state never relies on color alone. The popover uses native SwiftUI controls, semantic materials, SF Symbols, standard typography, and macOS spacing.

### Settings window

A standard resizable Settings window uses a native sidebar with these destinations:

- **General:** launch behavior, menu-bar behavior, handedness, and enable state;
- **Pointer & Click:** guided target exercise, semantic speed preset, tap-to-click option, drag behavior, and advanced tuning disclosure;
- **Scrolling:** live scroll card, rail visualization and width, speed, natural direction policy, and momentum;
- **Buttons:** clear remote illustration with assignable actions and reset;
- **Air Pointer:** availability, calibration, recentering, and sensitivity only when real motion is observed;
- **Keyboard:** automatic presentation, manual command, layout, and secure-field policy;
- **Diagnostics:** permissions, transport, last input, reconnect, redacted export, motion capture, and troubleshooting.

Pointer & Click and Scrolling show a live abstract touch surface. It visualizes contact position, contact patch, locked intent, and output without copying Apple production artwork. The rail appears in Settings and onboarding, but remains invisible during normal use.

### Visual and accessibility language

The app uses standard macOS window, toolbar, sidebar, form, slider, toggle, help, confirmation, and keyboard-navigation patterns. Tahoe materials are reserved for navigation and floating functional surfaces rather than decorative glass cards. It supports light and dark appearance, increased contrast, reduced transparency, reduced motion, keyboard navigation, VoiceOver, and full text scaling. Custom color is accent only and never the sole status indicator.

## Architecture

- `SiriRemoteTouchSessionInterpreter` is a pure state machine that classifies a contact and emits intents.
- `SiriRemotePointerFilter` converts aiming or dragging samples into fractional pointer deltas.
- `SiriRemoteScrollFilter` converts locked scroll samples into fractional pixel deltas and bounded momentum.
- `SiriRemoteErgonomicProfile` stores validated calibration values and schema version.
- `PointerController` remains the sole owner of Core Graphics mouse and scroll event posting.
- `RemoteSessionSupervisor` owns sleep, wake, reconnect, retry, and forced-release behavior.
- `RemoMouseModel` coordinates user-visible state and settings but contains no gesture heuristics.
- Settings views consume testable view models and never sit on the input-processing path.

The interpreter, pointer filter, scroll filter, and calibration fitter are independent value types with deterministic inputs and outputs. Hardware adapters only normalize reports. UI components never decode hardware, and transport code never owns gesture or presentation state.

## Reliability and errors

The remote may sleep to preserve battery. RemoMouse keeps passive discovery active, treats any button report as a wake hint, restarts touch monitoring with bounded retries, and returns to ready state after the first valid touch sample. Recovery never duplicates callbacks. Leaving ready state releases all generated mouse buttons, ends scrolling and momentum, resets touch baselines, and preserves the user's selected profile.

The interface distinguishes an expected sleeping state from a recoverable transport failure. Sleeping guidance says to press any remote button once. Repeated alerts are prohibited. Accessibility is requested only when genuinely absent; a stable signed installation at `/Applications/RemoMouse.app` must not prompt on every launch.

## Testing

Automated tests use synthetic and sanitized recorded sessions to cover:

- first-contact suppression, stationary jitter, contact-area changes, slow aiming, fast travel, reversal, sample gaps, and multi-display coordinates;
- click compression, stationary click, click-state sequencing, double-click, drag threshold, smooth drag onset, click during scroll pending, forced mouse-up, and disconnect during drag;
- rail eligibility, ambiguous intent, vertical lock, inward pointer escape, full-contact lock, slow scrolling, fast scrolling, natural direction, reversal, phases, momentum, and cancellation;
- calibration bounds, corrupt-profile recovery, schema migration, presets, reset, and Undo;
- sleep/wake transitions, bounded retry, callback ownership, and forced output release;
- menu and Settings states, accessibility labels, keyboard navigation, appearance variants, and reduced-motion behavior.

Hardware acceptance on the paired remote requires:

- twenty small targets clicked without press-induced pointer displacement;
- repeated click-drag-release with no jump and no stuck mouse-down;
- slow scrolling that can move a document by a few pixels at a time;
- fast scrolling through a long page with controllable momentum;
- pointer gestures beginning near the rail that do not accidentally scroll;
- scroll gestures that remain scrolling when the thumb drifts inward;
- ten consecutive remote sleep/wake cycles restoring touch without relaunch;
- a continuous 30-minute session without duplicate input, stuck state, growing latency, or material CPU growth.

## Scope boundaries

This redesign does not add a virtual game controller, cloud sync, an account system, telemetry, copied Apple artwork, or speculative motion behavior. Air Pointer appears only after actual motion samples are observed on the connected hardware. The initial implementation targets the paired first-generation remote and this Mac, while keeping handedness configurable for future left-hand support.

## Release gate

The redesign is ready for release only after automated tests, production packaging, signature verification, Accessibility continuity, the complete hardware acceptance exercise, and GitHub Actions pass. A release is created as a draft for explicit user review before publication.
