# RemoMouse

RemoMouse turns a first-generation Siri Remote into a precise, app-aware mouse and compact controller for macOS Tahoe.

## Status

Hardware validation is in progress. The current branch builds a local probe that determines which GameController and CoreHID inputs macOS exposes for the paired black Siri Remote. It does not generate system-wide pointer events yet.

## Requirements

- macOS Tahoe 26.0 or newer
- Xcode 26.6 or newer
- A first-generation black Siri Remote paired in System Settings → Bluetooth

## Build and test

```bash
swift test --parallel
Scripts/package-probe-app.sh debug
open .build/RemoMouseProbe.app
```

## Privacy

RemoMouse is local-only. Hardware captures stay under the user's Application Support directory, and committed reports must redact device identifiers, Bluetooth addresses, usernames, and home-directory paths.

## Project documentation

- [Product and technical design](docs/superpowers/specs/2026-08-09-remomouse-design.md)
- [Hardware-validation plan](docs/superpowers/plans/2026-08-09-remomouse-hardware-validation.md)
- [Hardware-validation issue](https://github.com/kefrulz/RemoMouse/issues/1)
