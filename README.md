# RemoMouse

RemoMouse turns a first-generation Siri Remote into a precise, app-aware mouse and compact controller for macOS Tahoe.

## Status

The first usable local build is available. It runs in the menu bar, reads the paired first-generation Siri Remote through macOS HID, and maps its touch surface and physical click to the Mac pointer. Menu acts as secondary click. Pointer speed and pause/resume are available from the menu-bar popover.

## Requirements

- macOS Tahoe 26.0 or newer
- Xcode 26.6 or newer
- A first-generation black Siri Remote paired in System Settings → Bluetooth

## Build and test

```bash
swift test --parallel
Scripts/package-app.sh release
open .build/RemoMouse.app
```

On first launch, grant RemoMouse access in System Settings → Privacy & Security → Accessibility. Press a remote button to wake it after it has been idle.

## Privacy

RemoMouse is local-only. Hardware captures stay under the user's Application Support directory, and committed reports must redact device identifiers, Bluetooth addresses, usernames, and home-directory paths.

## Project documentation

- [Product and technical design](docs/superpowers/specs/2026-08-09-remomouse-design.md)
- [Hardware-validation plan](docs/superpowers/plans/2026-08-09-remomouse-hardware-validation.md)
- [Hardware-validation issue](https://github.com/kefrulz/RemoMouse/issues/1)
