import CryptoKit
import Foundation
import RemoMouseDomain
import RemoMouseHardware

public struct ProbeMetadata: Codable, Equatable, Sendable {
    public let osVersion: String
    public let osBuild: String
    public let appVersion: String

    public init(osVersion: String, osBuild: String, appVersion: String) {
        self.osVersion = osVersion
        self.osBuild = osBuild
        self.appVersion = appVersion
    }

    public static var current: ProbeMetadata {
        fromOperatingSystemVersionString(
            ProcessInfo.processInfo.operatingSystemVersionString,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                ?? "Development"
        )
    }

    public static func fromOperatingSystemVersionString(
        _ value: String,
        appVersion: String
    ) -> ProbeMetadata {
        let prefix = "Version "
        let buildMarker = " (Build "
        guard value.hasPrefix(prefix),
              let markerRange = value.range(of: buildMarker),
              value.hasSuffix(")")
        else {
            return ProbeMetadata(osVersion: value, osBuild: "Unknown", appVersion: appVersion)
        }
        let version = value[value.index(value.startIndex, offsetBy: prefix.count)..<markerRange.lowerBound]
        let buildStart = markerRange.upperBound
        let buildEnd = value.index(before: value.endIndex)
        return ProbeMetadata(
            osVersion: "macOS \(version)",
            osBuild: String(value[buildStart..<buildEnd]),
            appVersion: appVersion
        )
    }
}

public enum CaptureRecord: Codable, Equatable, Sendable {
    case remote(RemoteEvent)
    case hidReport(
        timestampNanoseconds: UInt64,
        deviceToken: String,
        reportID: UInt32,
        bytes: Data
    )
    case device(timestampNanoseconds: UInt64, summary: HIDDeviceSummary)
    case note(timestampNanoseconds: UInt64, value: String)
    case warning(timestampNanoseconds: UInt64, value: String)

    public var timestampNanoseconds: UInt64 {
        switch self {
        case let .remote(event): Self.remoteTimestamp(event)
        case let .hidReport(timestamp, _, _, _): timestamp
        case let .device(timestamp, _): timestamp
        case let .note(timestamp, _): timestamp
        case let .warning(timestamp, _): timestamp
        }
    }

    private static func remoteTimestamp(_ event: RemoteEvent) -> UInt64 {
        switch event {
        case .connected, .disconnected:
            0
        case let .touch(sample):
            sample.timestampNanoseconds
        case let .button(timestamp, _, _):
            timestamp
        case let .motion(sample):
            sample.timestampNanoseconds
        case let .battery(timestamp, _):
            timestamp
        }
    }

    public var isHIDReport: Bool {
        if case .hidReport = self { true } else { false }
    }

    public var warningValue: String? {
        if case let .warning(_, value) = self { value } else { nil }
    }
}

public struct CaptureDocument: Equatable, Sendable {
    public let fileURL: URL
    public let metadata: ProbeMetadata
    public let records: [CaptureRecord]

    public init(fileURL: URL, metadata: ProbeMetadata, records: [CaptureRecord]) {
        self.fileURL = fileURL
        self.metadata = metadata
        self.records = records.sorted(by: Self.recordOrder)
    }

    private static func recordOrder(_ lhs: CaptureRecord, _ rhs: CaptureRecord) -> Bool {
        if lhs.timestampNanoseconds != rhs.timestampNanoseconds {
            return lhs.timestampNanoseconds < rhs.timestampNanoseconds
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let lhsData = (try? encoder.encode(lhs)) ?? Data()
        let rhsData = (try? encoder.encode(rhs)) ?? Data()
        return lhsData.lexicographicallyPrecedes(rhsData)
    }
}

public enum CaptureDigest {
    private struct Payload: Codable {
        let metadata: ProbeMetadata
        let records: [CaptureRecord]
    }

    public static func sha256(_ document: CaptureDocument) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(Payload(
            metadata: document.metadata,
            records: document.records
        ))
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
