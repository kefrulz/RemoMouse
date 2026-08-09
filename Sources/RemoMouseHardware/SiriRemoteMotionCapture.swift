import Foundation

public struct SiriRemoteRawMotionReport: Sendable {
    public let reportID: UInt32
    public let bytes: Data
    public let timestampNanoseconds: UInt64

    public init(reportID: UInt32, bytes: Data, timestampNanoseconds: UInt64) {
        self.reportID = reportID
        self.bytes = bytes
        self.timestampNanoseconds = timestampNanoseconds
    }
}

public enum SiriRemoteMotionCaptureEncoder {
    private struct Record: Encodable {
        let reportID: UInt32
        let bytes: Data
        let timestampNanoseconds: UInt64
    }

    public static func encode(_ reports: [SiriRemoteRawMotionReport]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var output = Data()

        for report in reports {
            output.append(try encoder.encode(Record(
                reportID: report.reportID,
                bytes: report.bytes,
                timestampNanoseconds: report.timestampNanoseconds
            )))
            output.append(0x0A)
        }
        return output
    }
}

public struct SiriRemoteMotionCaptureBudget: Sendable {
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

    public init(maxReports: Int = 5_000, maxBytes: Int = 8 * 1_024 * 1_024) {
        self.maxReports = maxReports
        self.maxBytes = maxBytes
    }

    public mutating func record(byteCount incomingByteCount: Int) -> Decision {
        guard !didReachLimit else { return .ignored }
        guard incomingByteCount >= 0,
              reportCount < maxReports,
              incomingByteCount <= maxBytes - byteCount
        else {
            didReachLimit = true
            return .limitReached
        }

        reportCount += 1
        byteCount += incomingByteCount
        return .accepted
    }
}
