# RemoMouse

RemoMouse turns a first-generation Siri Remote into a one-handed pointer and system controller for macOS Tahoe. It is native, local-only, and open source.

## Status

RemoMouse 0.1.0 is the current public beta. The repository's development build adds a redesigned right-thumb experience: adaptive pointer filtering, click anchoring, click-and-drag, a dedicated right-edge scroll rail, trackpad-style scroll phases and momentum, persistent settings, and guided personal calibration.

The menu-bar popover keeps everyday controls compact. The native Settings window contains Pointer & Click, Scrolling, Buttons, Air Pointer, Keyboard, and Diagnostics sections. Per-app profiles, editable button mappings, launch at login, notarization, and automatic updates remain future work.

## Download

Download the latest app and checksum from [GitHub Releases](https://github.com/kefrulz/RemoMouse/releases). See the [installation guide](docs/INSTALLATION.md) for pairing, Accessibility permission, and Gatekeeper instructions.

## Requirements

- macOS Tahoe 26.0 or newer
- A first-generation black Siri Remote paired in System Settings → Bluetooth

Building from source additionally requires Xcode 26.6 or newer.

## Default controls

| Remote input | Action |
| --- | --- |
| One-thumb touch | Move the pointer with adaptive precision |
| Physical touch-surface click | Primary click, anchored so the pointer does not jump |
| Click and move | Drag with the primary button held |
| Right-edge thumb gesture | Smooth scrolling with momentum |
| Two-finger touch | Optional precision scrolling |
| Menu | Secondary click |
| Play/Pause | Toggle Pointer and Scroll modes |
| Volume | Adjust pointer speed |
| Home/TV | Mission Control |
| Siri | Pause/resume |

The default profile is optimized for holding the remote in the right hand and operating it with one thumb. Open **Settings → Pointer & Click → Calibrate** for a guided six-step personal fit. Calibration can be skipped; conservative defaults are applied immediately.

## Build and test

```bash
swift test --parallel
Scripts/package-app.sh release
open .build/RemoMouse.app
```

On first launch, open the menu-bar popover and choose **Allow Accessibility…**, then enable RemoMouse in System Settings → Privacy & Security → Accessibility. RemoMouse never prompts automatically on later launches. Press a remote button to wake it after it has been idle; the input service retries when the remote becomes active again.

## Compatibility note

Buttons use public IOKit HID APIs. On current macOS, first-generation touch data is exposed through Apple's private `MultitouchSupport` framework. That compatibility bridge is dynamically loaded, strictly filtered to the Siri Remote, and documented in [Architecture](docs/ARCHITECTURE.md). This prevents initial Mac App Store distribution and may require updates after macOS changes.

Air Pointer appears only when macOS delivers real motion samples from the connected remote. It stays unavailable when the hardware or operating system exposes no usable motion stream; touch and button input continue normally. The evidence and release gate are documented in the [motion capability report](docs/hardware/first-generation-motion-report.md).

## Privacy

RemoMouse is local-only. Hardware captures stay under the user's Application Support directory, and committed reports must redact device identifiers, Bluetooth addresses, usernames, and home-directory paths.

## Roadmap

- Per-app profiles and customizable mappings
- Developer ID signing, notarization, and automatic updates

## Contributing and security

Contributions are welcome under [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities privately according to [SECURITY.md](SECURITY.md). RemoMouse is licensed under the [MIT License](LICENSE).

## Project documentation

- [Product and technical design](docs/superpowers/specs/2026-08-09-remomouse-design.md)
- [One-thumb ergonomic redesign](docs/superpowers/specs/2026-08-10-one-thumb-redesign-design.md)
- [Hardware-validation plan](docs/superpowers/plans/2026-08-09-remomouse-hardware-validation.md)
- [Hardware-validation issue](https://github.com/kefrulz/RemoMouse/issues/1)

RemoMouse is an independent project and is not affiliated with or endorsed by Apple Inc. Apple TV and Siri Remote are trademarks of Apple Inc.
