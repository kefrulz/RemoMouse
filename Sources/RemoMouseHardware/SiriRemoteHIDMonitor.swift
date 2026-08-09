@preconcurrency import IOKit.hid
import Foundation

public struct SiriRemoteElementValue: Sendable {
    public let usagePage: UInt32
    public let usage: UInt32
    public let value: Int
    public let logicalMinimum: Int
    public let logicalMaximum: Int

    /// macOS may expose the remote's touch-surface compression either in the
    /// vendor report or as a standard HID Button 1 value, depending on the
    /// host and Bluetooth stack.
    public var primaryButtonPressed: Bool? {
        guard usagePage == 0x09, usage == 0x01 else { return nil }
        return value != 0
    }
}

public enum SiriRemoteHIDEvent: Sendable {
    case connected
    case disconnected
    case frame(SiriRemoteFrame)
    case element(SiriRemoteElementValue)
}

public final class SiriRemoteHIDMonitor: @unchecked Sendable {
    static let managerOpenOptions = IOOptionBits(kIOHIDOptionsTypeNone)

    public typealias Handler = @Sendable (SiriRemoteHIDEvent) -> Void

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
    private let handler: Handler
    private var reportBuffers: [Int: ReportBuffer] = [:]
    private var isStarted = false

    public init(handler: @escaping Handler) {
        self.handler = handler
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    deinit { stop() }

    public func start() {
        guard !isStarted else { return }
        isStarted = true

        let matching: [String: Any] = [
            kIOHIDVendorIDKey: 76,
            kIOHIDProductIDKey: 621,
            kIOHIDPrimaryUsagePageKey: 12,
            kIOHIDPrimaryUsageKey: 1,
        ]
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, Self.deviceMatched, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, Self.deviceRemoved, context)
        IOHIDManagerRegisterInputValueCallback(manager, Self.inputValue, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        // Do not seize the consumer-control interface. GameController needs to
        // coalesce it with the remote's sensor interface before it can publish
        // GCMotion. Seizing here made touch/buttons work while starving motion.
        IOHIDManagerOpen(manager, Self.managerOpenOptions)
    }

    public func stop() {
        guard isStarted else { return }
        isStarted = false
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        reportBuffers.removeAll()
    }

    private func didMatch(_ device: IOHIDDevice) {
        let key = Self.key(for: device)
        guard reportBuffers[key] == nil else { return }
        let property = IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString)
        let advertised = (property as? NSNumber)?.intValue ?? 128
        let buffer = ReportBuffer(capacity: max(advertised, 128))
        reportBuffers[key] = buffer
        IOHIDDeviceRegisterInputReportCallback(
            device,
            buffer.bytes,
            buffer.capacity,
            Self.inputReport,
            Unmanaged.passUnretained(self).toOpaque()
        )
        handler(.connected)
    }

    private func didRemove(_ device: IOHIDDevice) {
        reportBuffers.removeValue(forKey: Self.key(for: device))
        if reportBuffers.isEmpty { handler(.disconnected) }
    }

    private func didReceiveReport(bytes: UnsafeMutablePointer<UInt8>, length: CFIndex) {
        guard length > 0 else { return }
        let data = Data(bytes: bytes, count: length)
        if let frame = SiriRemoteReportDecoder.decode(data) {
            handler(.frame(frame))
        }
    }

    private func didReceiveValue(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        handler(.element(SiriRemoteElementValue(
            usagePage: IOHIDElementGetUsagePage(element),
            usage: IOHIDElementGetUsage(element),
            value: IOHIDValueGetIntegerValue(value),
            logicalMinimum: IOHIDElementGetLogicalMin(element),
            logicalMaximum: IOHIDElementGetLogicalMax(element)
        )))
    }

    private static func key(for device: IOHIDDevice) -> Int {
        Int(bitPattern: Unmanaged.passUnretained(device).toOpaque())
    }

    private static let deviceMatched: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<SiriRemoteHIDMonitor>.fromOpaque(context).takeUnretainedValue().didMatch(device)
    }

    private static let deviceRemoved: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<SiriRemoteHIDMonitor>.fromOpaque(context).takeUnretainedValue().didRemove(device)
    }

    private static let inputValue: IOHIDValueCallback = { context, _, _, value in
        guard let context else { return }
        Unmanaged<SiriRemoteHIDMonitor>.fromOpaque(context).takeUnretainedValue().didReceiveValue(value)
    }

    private static let inputReport: IOHIDReportCallback = { context, _, _, _, _, bytes, length in
        guard let context else { return }
        Unmanaged<SiriRemoteHIDMonitor>.fromOpaque(context).takeUnretainedValue()
            .didReceiveReport(bytes: bytes, length: length)
    }
}
