@preconcurrency import IOKit.hid
import Foundation

public enum SiriRemoteMotionEvent: Sendable {
    case connected
    case disconnected
    case report(SiriRemoteRawMotionReport)
    case warning(String)
}

/// Passively observes only the first-generation Siri Remote sensor interface.
/// It never seizes a HID device and never generates pointer output.
public final class SiriRemoteMotionMonitor: @unchecked Sendable {
    static let matchingCriteria: [String: Int] = [
        kIOHIDVendorIDKey: 76,
        kIOHIDProductIDKey: 621,
        kIOHIDPrimaryUsagePageKey: 0xFF00,
        kIOHIDPrimaryUsageKey: 0x10,
    ]

    private final class ReportBuffer {
        let bytes: UnsafeMutablePointer<UInt8>
        let capacity: Int

        init(capacity: Int) {
            self.capacity = capacity
            bytes = .allocate(capacity: capacity)
            bytes.initialize(repeating: 0, count: capacity)
        }

        deinit { bytes.deallocate() }
    }

    private let manager: IOHIDManager
    private var reportBuffers: [Int: ReportBuffer] = [:]
    private var continuation: AsyncStream<SiriRemoteMotionEvent>.Continuation?
    private var isStarted = false

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    deinit { stop() }

    public func events() -> AsyncStream<SiriRemoteMotionEvent> {
        let pair = AsyncStream<SiriRemoteMotionEvent>.makeStream()
        continuation?.finish()
        continuation = pair.continuation
        start()
        return pair.stream
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatching(manager, Self.matchingCriteria as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, Self.deviceMatched, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, Self.deviceRemoved, context)
        IOHIDManagerScheduleWithRunLoop(
            manager,
            CFRunLoopGetMain(),
            CFRunLoopMode.commonModes.rawValue
        )

        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if result != kIOReturnSuccess {
            continuation?.yield(.warning("Unable to open the Siri Remote sensor interface (\(result))"))
        }
    }

    public func stop() {
        guard isStarted else { return }
        isStarted = false
        IOHIDManagerUnscheduleFromRunLoop(
            manager,
            CFRunLoopGetMain(),
            CFRunLoopMode.commonModes.rawValue
        )
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        reportBuffers.removeAll()
        continuation?.finish()
        continuation = nil
    }

    private func didMatch(_ device: IOHIDDevice) {
        let key = Self.key(for: device)
        guard reportBuffers[key] == nil else { return }

        let requestedInterval = NSNumber(value: 8_000)
        if !IOHIDDeviceSetProperty(
            device,
            kIOHIDReportIntervalKey as CFString,
            requestedInterval
        ) {
            continuation?.yield(.warning("The Siri Remote sensor rejected its sampling interval"))
        }

        let property = IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString)
        let advertised = (property as? NSNumber)?.intValue ?? 256
        let buffer = ReportBuffer(capacity: max(advertised, 256))
        reportBuffers[key] = buffer
        IOHIDDeviceRegisterInputReportCallback(
            device,
            buffer.bytes,
            buffer.capacity,
            Self.inputReport,
            Unmanaged.passUnretained(self).toOpaque()
        )
        continuation?.yield(.connected)
    }

    private func didRemove(_ device: IOHIDDevice) {
        reportBuffers.removeValue(forKey: Self.key(for: device))
        if reportBuffers.isEmpty {
            continuation?.yield(.disconnected)
        }
    }

    private func didReceiveReport(
        reportID: UInt32,
        bytes: UnsafeMutablePointer<UInt8>,
        length: CFIndex
    ) {
        guard length > 0 else { return }
        continuation?.yield(.report(SiriRemoteRawMotionReport(
            reportID: reportID,
            bytes: Data(bytes: bytes, count: length),
            timestampNanoseconds: DispatchTime.now().uptimeNanoseconds
        )))
    }

    private static func key(for device: IOHIDDevice) -> Int {
        Int(bitPattern: Unmanaged.passUnretained(device).toOpaque())
    }

    private static let deviceMatched: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<SiriRemoteMotionMonitor>.fromOpaque(context).takeUnretainedValue()
            .didMatch(device)
    }

    private static let deviceRemoved: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<SiriRemoteMotionMonitor>.fromOpaque(context).takeUnretainedValue()
            .didRemove(device)
    }

    private static let inputReport: IOHIDReportCallback = {
        context, _, _, _, reportID, bytes, length in
        guard let context else { return }
        Unmanaged<SiriRemoteMotionMonitor>.fromOpaque(context).takeUnretainedValue()
            .didReceiveReport(reportID: reportID, bytes: bytes, length: length)
    }
}
