# Installation

## Requirements

- macOS Tahoe 26.0 or newer
- First-generation black Siri Remote (A1513/A1962)
- Bluetooth and Accessibility access

## Install a release

1. Download `RemoMouse-v0.1.0-macOS.zip` from GitHub Releases.
2. Verify the adjacent SHA-256 checksum if desired: `shasum -a 256 -c RemoMouse-v0.1.0-macOS.zip.sha256`.
3. Unzip and move `RemoMouse.app` to Applications.
4. Control-click the app and choose Open for the first launch.
5. Open the RemoMouse menu-bar popover and choose **Allow Accessibility…**.
6. Enable RemoMouse in System Settings → Privacy & Security → Accessibility.
7. Pair the remote in System Settings → Bluetooth and press a button to wake it.

Version 0.1.0 is ad-hoc signed by GitHub Actions and is not notarized. A future release can become normally double-clickable after a Developer ID identity and notarization credentials are configured.

## Default controls

| Remote input | Mac action |
| --- | --- |
| One-finger touch | Move pointer; a vertical right-edge gesture scrolls with momentum |
| Touch-surface click | Primary click / drag |
| Two-finger touch | Continuous precision scroll with momentum |
| Menu | Secondary click |
| Play/Pause | Toggle Pointer and Scroll modes |
| Volume Up/Down | Adjust pointer speed |
| Home/TV | Mission Control |
| Siri | Pause or resume RemoMouse |

## Troubleshooting

- If touch is unavailable after launch, press a remote button. The app retries the multitouch service when the remote wakes.
- A new touch, click, mode change, or pause stops scroll momentum immediately.
- If output does not move the pointer, enable RemoMouse under System Settings → Privacy & Security → Accessibility.
- RemoMouse does not request Accessibility automatically. A newly downloaded ad-hoc-signed beta may need one new approval after replacement; ordinary relaunches of the same build retain it.
- The remote cannot control Apple TV while paired to the Mac.
