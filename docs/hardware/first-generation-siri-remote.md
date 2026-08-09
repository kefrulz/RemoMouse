# First-Generation Siri Remote Hardware Report

## Validated Environment

- Hardware: black first-generation Siri Remote
- Connection: paired directly to the Mac over Bluetooth Low Energy
- Mac: Apple silicon MacBook Air
- OS: macOS 26.5.1
- OS build: 25F80
- Probe version: 0.1.0

## Observed Input Routes

- GameController detected: No
- CoreHID candidate detected: Yes
- CoreHID interfaces detected: 8
- Raw HID reports captured: 588
- HID report IDs: 250
- Touch decoded by the validation probe: No
- Motion decoded by the validation probe: No
- Battery decoded by the validation probe: No

The remote enumerated as eight external Bluetooth Low Energy HID interfaces. Their top-level usages include consumer controls, digitizer input, sensors, proximity, and Apple vendor-defined device-management data. GameController did not publish a controller for the paired remote during the same session.

Apple documents the CoreHID and IOKit HID APIs used by this project, but does not publish a direct-to-Mac compatibility profile for this remote generation. The interface topology, report identifier, and device-specific semantics recorded here are therefore hardware-derived compatibility data. They will be kept behind pure decoders and validated with sanitized replay fixtures plus physical-device regression tests.

## Button Report Evidence

Report ID `250` is a two-byte state report. The first byte remained `0xFA`. The second byte returned to `0x00` between presses and exposed seven distinct nonzero single-bit values during the ordered button exercise:

`0x01`, `0x02`, `0x04`, `0x08`, `0x10`, `0x20`, `0x80`

This establishes that all seven physical controls can be represented as independent press state without relying on timing-only inference. The raw capture remains local under Application Support and is intentionally not committed.

## Production Transport Decision

The production first-generation transport will use the public IOKit HID user-space API:

1. Match the validated Apple Bluetooth vendor and remote product identifiers.
2. Enumerate every interface belonging to the physical remote.
3. Consume standard IOHID element callbacks for consumer-control buttons, digitizer coordinates/contact state, and sensor values.
4. Normalize those values behind `RemoteTransport` and pure decoders with sanitized replay fixtures.
5. Keep GameController as an optional future fast path, with duplicate suppression if macOS begins publishing this remote through both routes.

This path avoids a kernel extension, DriverKit driver, external runtime, network dependency, and guessed Bluetooth protocol. It remains compatible with direct signed and notarized GitHub distribution.

## Generated Capture Summary

- GameController detected: No
- CoreHID candidate detected: Yes
- Touch observed: No
- Motion observed: No
- Battery observed: No
- Captured buttons: None
- HID report IDs: 250
- Remote events: 0
- HID reports: 588
- Warnings: None
- Capture SHA-256: `818ca2bda94c90fe1e32c8d0df36893e03fd925d2b21de996e6e7e1ecaa5224d`

The `Touch observed`, `Motion observed`, and `Captured buttons` fields above refer to normalized domain events. The validation probe intentionally stored the hardware input as raw HID evidence; normalization is the next milestone.
