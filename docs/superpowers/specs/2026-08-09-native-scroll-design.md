# Native-Style Scrolling Design

## Goal

Make right-edge one-thumb and two-finger scrolling feel like a macOS trackpad: responsive at first contact, precise at low speed, fast when swiped, stable while clicking, and naturally decelerating after release.

## Interaction

The existing gesture rules remain unchanged. A contact that begins on the rightmost 18 percent of the touch surface locks to vertical scrolling after deliberate vertical travel. Two-finger touch and explicit Scroll mode use the whole surface. Pointer gestures never acquire scroll behavior midway through a contact unless they began in the eligible edge region.

Scroll output is continuous and pixel-based. Each contact sends an explicit begin phase on its first nonzero output, changed phases while moving, and an end phase on release. A sufficiently recent, deliberate swipe starts a short momentum phase. New touch, click, pause, mode change, disconnect, or quit cancels momentum immediately.

## Dynamics

The pure scroll filter keeps the existing dead zone, contact-lifetime axis lock, exponential smoothing, and fractional-pixel accumulation. It additionally tracks timestamped output velocity. Motion below the jitter threshold never contributes velocity. Momentum is permitted only when the last meaningful sample is recent and exceeds a minimum speed. Momentum uses exponential decay, has a hard maximum duration, and preserves fractional pixels so slow tails end cleanly instead of stepping or oscillating.

Speed uses the existing RemoMouse speed setting. Slow movement stays close to one-to-one pixel control; larger deltas receive a bounded acceleration curve so a thumb swipe can traverse long documents without excessive repetition.

## Components

- `SiriRemoteScrollFilter` converts timestamped touch deltas into pixel output and exposes a bounded momentum state on contact end.
- `SiriRemoteScrollMomentum` is a pure value type advanced by elapsed time and covered by deterministic tests.
- `PointerController` owns gesture phases, posts continuous Core Graphics scroll events, and runs the cancellable momentum clock on the main actor.
- `RemoMouseModel` cancels active output through the existing release path whenever control state changes.

## Safety and testing

Automated tests cover jitter rejection, low-speed fractional accumulation, bounded acceleration, recent-swipe momentum, stale-swipe rejection, monotonic decay, termination, and cancellation. Hardware verification covers right-edge and two-finger initiation, click stability, short precision movement, fast swipes, immediate interruption, sleep/wake, and pointer-mode isolation.

The implementation adds no dependency and never synthesizes scroll output without Accessibility trust.
