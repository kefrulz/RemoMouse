# Architecture

RemoMouse separates device input, interpretation, macOS output, and UI state so hardware compatibility code remains isolated and testable.

## Input routes

- Consumer buttons use public IOKit HID and exclusively open only the remote's consumer-control interface. This prevents macOS from also launching Music or changing volume for inputs RemoMouse owns.
- The first-generation touch surface is published by macOS as `AppleEmbeddedBluetoothTouch`, backed by vendor report 255 rather than standard X/Y HID elements. RemoMouse dynamically loads Apple's private `MultitouchSupport` framework and filters its device list to Apple vendor 76, product 621. Built-in trackpads are ignored.
- GameController remains an optional compatibility route for remote generations macOS publishes there.

The private multitouch dependency is why the initial distribution targets GitHub rather than the Mac App Store. It is dynamically resolved at runtime, isolated in `CMultitouchBridge`, and fails closed if Apple removes or changes the symbols.

## Input safety

Touch frames pass through dead-zone filtering, exponential smoothing, axis locking, fractional pixel accumulation, bounded acceleration, jump rejection, and click stabilization. Scrolling emits continuous pixel events with explicit gesture phases and a short velocity-derived momentum tail. New contact, click, disconnect, pause, mode change, or termination cancels momentum and releases generated mouse state.

## Privacy

The app has no networking or telemetry. Hardware captures remain local. Exported reports redact usernames, home paths, device identifiers, and Bluetooth addresses before writing.
