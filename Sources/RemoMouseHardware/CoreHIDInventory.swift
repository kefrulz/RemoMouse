import CoreHID
import Foundation
import RemoMouseDomain

public struct HIDDeviceSummary: Codable, Equatable, Sendable {
    public let deviceToken: String
    public let vendorID: UInt32
    public let productID: UInt32
    public let isBuiltIn: Bool
    public let transport: String?
    public let product: String?
    public let manufacturerToken: String?
    public let descriptorByteCount: Int
    public let elementCount: Int
    public let reportIDs: [UInt32]

    public init(
        deviceToken: String = "unavailable",
        vendorID: UInt32,
        productID: UInt32,
        isBuiltIn: Bool,
        transport: String? = nil,
        product: String? = nil,
        manufacturerToken: String? = nil,
        descriptorByteCount: Int = 0,
        elementCount: Int = 0,
        reportIDs: [UInt32] = []
    ) {
        self.deviceToken = deviceToken
        self.vendorID = vendorID
        self.productID = productID
        self.isBuiltIn = isBuiltIn
        self.transport = transport
        self.product = product
        self.manufacturerToken = manufacturerToken
        self.descriptorByteCount = descriptorByteCount
        self.elementCount = elementCount
        self.reportIDs = Array(Set(reportIDs)).sorted()
    }

    public var isRemoteCandidate: Bool {
        vendorID == 1452 && !isBuiltIn
    }
}

public enum HIDInventoryEvent: Equatable, Sendable {
    case matched(HIDDeviceSummary)
    case report(
        deviceToken: String,
        reportID: UInt32,
        bytes: Data,
        timestampNanoseconds: UInt64
    )
    case removed(deviceToken: String)
    case warning(String)
}

public struct HIDCaptureBudget: Equatable, Sendable {
    public enum Decision: Equatable, Sendable {
        case accepted
        case limitReached
        case ignored
    }

    public private(set) var reportCount = 0
    public private(set) var byteCount = 0
    private let maxReports: Int
    private let maxBytes: Int
    private var didReachLimit = false

    public init(maxReports: Int = 10_000, maxBytes: Int = 16 * 1_024 * 1_024) {
        self.maxReports = maxReports
        self.maxBytes = maxBytes
    }

    public mutating func record(byteCount incomingByteCount: Int) -> Decision {
        guard !didReachLimit else { return .ignored }
        guard reportCount < maxReports,
              byteCount <= maxBytes - incomingByteCount
        else {
            didReachLimit = true
            return .limitReached
        }
        reportCount += 1
        byteCount += incomingByteCount
        return .accepted
    }
}

public actor CoreHIDInventory {
    private struct MonitoredDevice {
        let token: String
        let task: Task<Void, Never>?
    }

    private let manager = HIDDeviceManager()
    private var managerTask: Task<Void, Never>?
    private var devices: [HIDDeviceClient.DeviceReference: MonitoredDevice] = [:]
    private var budgets: [String: HIDCaptureBudget] = [:]
    private var continuation: AsyncThrowingStream<HIDInventoryEvent, any Error>.Continuation?

    public init() {}

    public func events() -> AsyncThrowingStream<HIDInventoryEvent, any Error> {
        let pair = AsyncThrowingStream<HIDInventoryEvent, any Error>.makeStream()
        continuation?.finish()
        continuation = pair.continuation
        startIfNeeded()
        return pair.stream
    }

    public func stop() {
        managerTask?.cancel()
        managerTask = nil
        devices.values.forEach { $0.task?.cancel() }
        devices.removeAll()
        budgets.removeAll()
        continuation?.finish()
        continuation = nil
    }

    private func startIfNeeded() {
        guard managerTask == nil else { return }
        let manager = manager
        managerTask = Task { [weak self] in
            do {
                let stream = await manager.monitorNotifications(
                    matchingCriteria: [.init(isBuiltIn: false)]
                )
                for try await notification in stream {
                    guard !Task.isCancelled else { break }
                    await self?.handle(notification)
                }
            } catch is CancellationError {
                return
            } catch {
                await self?.finish(throwing: error)
            }
        }
    }

    private func handle(_ notification: HIDDeviceManager.Notification) async {
        switch notification {
        case let .deviceMatched(reference):
            await match(reference)
        case let .deviceRemoved(reference):
            remove(reference)
        @unknown default:
            continuation?.yield(.warning("Unknown HID manager notification"))
        }
    }

    private func match(_ reference: HIDDeviceClient.DeviceReference) async {
        guard devices[reference] == nil,
              let client = HIDDeviceClient(deviceReference: reference)
        else { return }

        let token = redactedToken(String(reference.deviceID))
        let vendorID = await client.vendorID
        let productID = await client.productID
        let isBuiltIn = await client.isBuiltIn
        let transport = await client.transport.map(Self.transportName)
        let product = await client.product
        let manufacturer = await client.manufacturer
        let descriptorByteCount = await client.descriptor.count
        let elements = await client.elements
        let summary = HIDDeviceSummary(
            deviceToken: token,
            vendorID: vendorID,
            productID: productID,
            isBuiltIn: isBuiltIn,
            transport: transport,
            product: product,
            manufacturerToken: manufacturer.map(redactedToken),
            descriptorByteCount: descriptorByteCount,
            elementCount: elements.count
        )
        continuation?.yield(.matched(summary))

        guard summary.isRemoteCandidate else {
            devices[reference] = MonitoredDevice(token: token, task: nil)
            return
        }

        budgets[token] = HIDCaptureBudget()
        let monitorTask = Task { [weak self] in
            do {
                let stream = await client.monitorNotifications(
                    reportIDsToMonitor: [HIDReportID.allReports],
                    elementsToMonitor: elements
                )
                for try await notification in stream {
                    guard !Task.isCancelled else { break }
                    await self?.handleClientNotification(notification, token: token)
                }
            } catch is CancellationError {
                return
            } catch {
                await self?.yieldWarning("HID monitor stopped: \(error.localizedDescription)")
            }
        }
        devices[reference] = MonitoredDevice(token: token, task: monitorTask)
    }

    private func handleClientNotification(
        _ notification: HIDDeviceClient.Notification,
        token: String
    ) {
        guard case let .inputReport(id, data, _) = notification,
              var budget = budgets[token]
        else { return }

        switch budget.record(byteCount: data.count) {
        case .accepted:
            budgets[token] = budget
            continuation?.yield(.report(
                deviceToken: token,
                reportID: UInt32(id?.rawValue ?? 0),
                bytes: data,
                timestampNanoseconds: DispatchTime.now().uptimeNanoseconds
            ))
        case .limitReached:
            budgets[token] = budget
            continuation?.yield(.warning("Raw report capture limit reached"))
        case .ignored:
            budgets[token] = budget
        }
    }

    private func remove(_ reference: HIDDeviceClient.DeviceReference) {
        guard let device = devices.removeValue(forKey: reference) else { return }
        device.task?.cancel()
        budgets.removeValue(forKey: device.token)
        continuation?.yield(.removed(deviceToken: device.token))
    }

    private func yieldWarning(_ warning: String) {
        continuation?.yield(.warning(warning))
    }

    private func finish(throwing error: any Error) {
        continuation?.finish(throwing: error)
        continuation = nil
        managerTask = nil
    }

    private func redactedToken(_ value: String) -> String {
        SensitiveValueRedactor(sensitiveValues: [value]).redact(value)
    }

    private static func transportName(_ transport: HIDDeviceTransport) -> String {
        switch transport {
        case .usb: "USB"
        case .bluetooth: "Bluetooth"
        case .bluetoothLowEnergy: "Bluetooth Low Energy"
        case .bluetoothAACP: "Bluetooth AACP"
        case .aid: "AID"
        case .i2c: "I2C"
        case .spi: "SPI"
        case .serial: "Serial"
        case .iap: "iAP"
        case .airPlay: "AirPlay"
        case .spu: "SPU"
        case .fifo: "FIFO"
        case .inductiveInBand: "Inductive In-Band"
        case .virtual: "Virtual"
        case let .unknown(value): "Unknown (\(value))"
        @unknown default: "Unknown"
        }
    }
}
