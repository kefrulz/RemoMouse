# Air Pointer and Ergonomic Scrolling Design

## Goal

Add an optional LG Magic Remote-style Air Pointer while keeping one-handed thumb input precise for pointer movement, clicking, dragging, and scrolling.

## Interaction model

RemoMouse has two explicit modes selected with a short Play/Pause press.

### Trackpad mode

- One-thumb touch moves the pointer.
- A physical touch-surface press performs primary click and drag.
- Menu performs secondary click.
- A vertical gesture beginning in the rightmost 18 percent of the touch surface scrolls vertically after 24 points of dominant vertical intent.
- A two-finger gesture scrolls from any part of the surface when the hardware reports two contacts.
- A gesture that begins outside the edge region remains pointer movement until the finger lifts.

### Air Pointer mode

- Gyroscope rotation moves the pointer using relative rate control.
- The complete touch surface performs precision scrolling, leaving the thumb free for scrolling without changing modes.
- A physical touch-surface press performs primary click.
- Menu performs secondary click.
- Play/Pause returns to Trackpad mode.

Volume Up and Volume Down adjust the active pointer sensitivity. Home/TV opens Mission Control. Siri pauses or resumes all RemoMouse output in either mode.

## Motion processing

Air Pointer consumes timestamped rotation samples from the first-generation remote's macOS sensor interface. Each axis passes through calibration bias subtraction, a dead zone, exponential smoothing, implausible-jump rejection, and an acceleration curve. Rotation around the remote's vertical and horizontal axes maps to relative screen movement; roll is ignored by default.

The first 500 milliseconds of steady samples after entering Air Pointer mode establish the neutral bias. Slow rotation provides pixel-level movement, while deliberate fast rotation traverses a display. When rotation remains inside the dead zone for 350 milliseconds, the pointer freezes and the bias adapts slowly to cancel thermal or hand drift. New deliberate rotation exits idle immediately.

If macOS does not expose usable sensor samples, Air Pointer remains unavailable, the app stays in Trackpad mode, and the menu explains that motion input was not detected. Missing motion must never impair buttons or touch input.

## Touch filtering and click stability

Scrolling uses a contact-lifetime axis lock, dead-zone rejection, exponential smoothing, and fractional pixel accumulation. Trackpad edge scrolling activates only when the gesture begins in the right-edge region and vertical travel dominates horizontal travel. Opposite-direction input cancels accumulated momentum immediately.

Physical click-down freezes touch-derived movement for 120 milliseconds while continuing to update the coordinate baseline. After that interval, continued contact can begin a drag without a cursor jump. Releasing the click clears the guard.

## Architecture

- `SiriRemoteMotionMonitor` reads and timestamps remote sensor input without generating macOS events.
- `SiriRemoteAirPointerFilter` performs calibration, drift compensation, smoothing, and rate-to-pointer conversion as a pure testable type.
- `SiriRemoteTouchIntentFilter` owns right-edge eligibility and contact-lifetime pointer/scroll intent.
- `PointerController` remains the only component that posts CoreGraphics mouse and scroll events.
- `RemoMouseModel` owns the explicit Trackpad/Air Pointer mode and hides Air Pointer when motion has not been observed.

Motion decoding stays isolated from the touch and consumer-button transports. It may use a hardware-derived compatibility decoder when macOS publishes opaque sensor reports, but it must not seize unrelated sensors or built-in Mac hardware.

## Safety and recovery

- Pause, disconnect, remote sleep, app termination, or mode change releases held mouse state and clears filter history.
- Stale motion samples older than 100 milliseconds are discarded.
- Samples outside validated physical ranges are ignored and counted only in local diagnostics.
- Waking the remote retries touch and motion discovery without restarting the app.
- No sensor, touch, or diagnostic data leaves the Mac.

## Verification

Automated tests cover calibration, dead zone, steady-state drift, slow and fast movement, stale samples, jump rejection, edge-scroll activation, axis locking, click stabilization, mode transitions, and forced release. Hardware verification covers Air Pointer entry/exit, drift while stationary, slow targeting, full-screen travel, scrolling while aiming, click stability, drag, sleep/wake, and loss of motion input.

## Release boundary

Air Pointer ships in the public beta only after the target A1513/A1962 remote produces a validated motion trace and the hardware checks show no uncontrolled pointer movement. If that validation is incomplete, v0.1.0 ships Trackpad mode and tracks Air Pointer in a public issue rather than exposing an unreliable toggle.
