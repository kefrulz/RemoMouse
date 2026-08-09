import Foundation
import RemoMouseDomain

public struct RecoveredCapture: Equatable, Sendable {
    public let document: CaptureDocument
    public let warnings: [String]
}

public actor EventRecorder {
    private let directory: URL
    private let partialURL: URL
    private let metadata: ProbeMetadata
    private let redactor: SensitiveValueRedactor
    private let maxHIDReports: Int
    private var hidReportCount = 0
    private var didWriteLimitWarning = false
    private var fileHandle: FileHandle?
    private let encoder: JSONEncoder

    public init(
        directory: URL = EventRecorder.defaultCaptureDirectory,
        metadata: ProbeMetadata = .current,
        sensitiveValues: [String] = [],
        maxHIDReports: Int = 10_000
    ) throws {
        self.directory = directory
        self.metadata = metadata
        self.redactor = SensitiveValueRedactor(sensitiveValues: sensitiveValues)
        self.maxHIDReports = maxHIDReports
        self.partialURL = directory.appending(path: "\(UUID().uuidString).partial")
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.sortedKeys]

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        guard FileManager.default.createFile(atPath: partialURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        self.fileHandle = try FileHandle(forWritingTo: partialURL)
    }

    public static var defaultCaptureDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "RemoMouse/Captures", directoryHint: .isDirectory)
    }

    public func append(_ record: CaptureRecord) throws {
        if record.isHIDReport {
            guard hidReportCount < maxHIDReports else {
                if !didWriteLimitWarning {
                    didWriteLimitWarning = true
                    try write(.warning(
                        timestampNanoseconds: record.timestampNanoseconds,
                        value: "Raw report capture limit reached"
                    ))
                }
                return
            }
            hidReportCount += 1
        }
        try write(record)
    }

    public func finish() throws -> CaptureDocument {
        guard let fileHandle else { throw CocoaError(.fileWriteUnknown) }
        try fileHandle.synchronize()
        try fileHandle.close()
        self.fileHandle = nil

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-")
        var finalURL = directory.appending(path: "\(timestamp)-hardware.remocapture")
        if FileManager.default.fileExists(atPath: finalURL.path) {
            finalURL = directory.appending(path: "\(timestamp)-\(UUID().uuidString)-hardware.remocapture")
        }
        try FileManager.default.moveItem(at: partialURL, to: finalURL)
        let records = try Self.decodeCompleteLines(at: finalURL).records
        return CaptureDocument(fileURL: finalURL, metadata: metadata, records: records)
    }

    public static func recoverPartialCaptures(
        in directory: URL = defaultCaptureDirectory
    ) throws -> [RecoveredCapture] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )
        .filter { $0.pathExtension == "partial" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
        .map { url in
            let decoded = try decodeCompleteLines(at: url)
            return RecoveredCapture(
                document: CaptureDocument(fileURL: url, metadata: .current, records: decoded.records),
                warnings: decoded.hadMalformedData
                    ? ["Ignored malformed trailing capture data"]
                    : []
            )
        }
    }

    private func write(_ record: CaptureRecord) throws {
        guard let fileHandle else { throw CocoaError(.fileWriteUnknown) }
        let encoded = try encoder.encode(record)
        let sanitized = redactor.redact(String(decoding: encoded, as: UTF8.self))
        var line = Data(sanitized.utf8)
        line.append(0x0A)
        try fileHandle.write(contentsOf: line)
    }

    private static func decodeCompleteLines(
        at url: URL
    ) throws -> (records: [CaptureRecord], hadMalformedData: Bool) {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        var records: [CaptureRecord] = []
        var malformed = false
        for line in data.split(separator: 0x0A, omittingEmptySubsequences: true) {
            do {
                records.append(try decoder.decode(CaptureRecord.self, from: Data(line)))
            } catch {
                malformed = true
            }
        }
        return (records, malformed)
    }
}
