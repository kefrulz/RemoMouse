# First-Generation Siri Remote Motion Capability Report

## Validated environment

- Hardware: black first-generation Siri Remote
- Connection: paired directly to an Apple silicon Mac over Bluetooth Low Energy
- OS: macOS 26.5.1 (build 25F80)
- App version: 0.1.0 beta

## Sensor topology

macOS publishes two remote-owned HID sensor interfaces on sensor usage page 32, with primary usages 66 and 224. Both interfaces match the validated first-generation Siri Remote vendor and product identifiers. The underlying Apple Bluetooth sensor driver is present and owns the vendor-defined physical sensor interface.

The diagnostic monitor opened only those two remote sensor interfaces, without seizure. It requested an 8,000-microsecond report interval using the public per-client `ReportInterval` property documented in the installed macOS SDK.

## Controlled capture result

- Capture duration: 20 seconds
- Motion sequence: neutral, yaw, pitch, roll, neutral
- Sensor interfaces matched: 2
- Raw reports delivered to the standard IOHID client: 0
- Report IDs: none
- Report lengths: none
- Measured cadence: unavailable
- Usable rotation axes: 0
- Stable neutral region: not measurable
- Local trace SHA-256: `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`

The local IOHID client queues remained empty during controlled movement even after the sensor interval request was accepted. The raw physical sensor interface is marked privileged and is consumed by Apple's Bluetooth sensor driver. The public GameController route also does not enumerate this paired remote on the validated Mac. No raw bytes or device identifiers are included in this report.

## Release gate

Air Pointer does not ship in v0.1.0. The required two changing rotation axes and stable neutral region were not observable through the validated user-space routes, so exposing an Air Pointer toggle would risk drift or fabricated decoding. Trackpad pointer, click, buttons, and precision scrolling remain independent and available.

Further work is limited to a documented compatibility investigation of the macOS HID event-service sensor route. Air Pointer may ship only after a future controlled trace establishes real axes, scale, cadence, and neutral behavior on the target hardware.
