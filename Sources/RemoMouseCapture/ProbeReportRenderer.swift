import Foundation
import RemoMouseDomain

public enum ProbeReportRenderer {
    public static func markdown(
        for document: CaptureDocument,
        sensitiveValues: [String] = []
    ) throws -> String {
        let remoteEvents = document.records.compactMap { record -> RemoteEvent? in
            if case let .remote(event) = record { event } else { nil }
        }
        let summaries = document.records.compactMap { record in
            if case let .device(_, summary) = record { summary } else { nil }
        }
        let reports = document.records.compactMap { record -> UInt32? in
            if case let .hidReport(_, _, reportID, _) = record { reportID } else { nil }
        }
        let buttons = remoteEvents.compactMap { event -> RemoteButton? in
            if case let .button(_, button, _) = event { button } else { nil }
        }
        let touches = remoteEvents.compactMap { event -> TouchSample? in
            if case let .touch(sample) = event { sample } else { nil }
        }
        let warnings = document.records.compactMap(\.warningValue)
        let digest = try CaptureDigest.sha256(document)

        let lines = [
            "# Siri Remote Hardware Report",
            "",
            "- GameController detected: \(yesNo(remoteEvents.contains(where: isGameControllerConnection)))",
            "- CoreHID candidate detected: \(yesNo(summaries.contains(where: \.isRemoteCandidate)))",
            "- Touch observed: \(yesNo(!touches.isEmpty))",
            "- Motion observed: \(yesNo(remoteEvents.contains(where: isMotion)))",
            "- Battery observed: \(yesNo(remoteEvents.contains(where: isBattery)))",
            "- Captured buttons: \(list(buttons.map(\.rawValue)))",
            "- HID report IDs: \(list(reports.map(String.init)))",
            "- OS: \(document.metadata.osVersion)",
            "- OS build: \(document.metadata.osBuild)",
            "- App version: \(document.metadata.appVersion)",
            "- Remote events: \(remoteEvents.count)",
            "- HID reports: \(reports.count)",
            "- Touch X range: \(range(touches.map(\.x)))",
            "- Touch Y range: \(range(touches.map(\.y)))",
            "- Warnings: \(list(warnings))",
            "- Capture SHA-256: \(digest)",
        ]
        let markdown = lines.joined(separator: "\n")
        return SensitiveValueRedactor(sensitiveValues: sensitiveValues).redact(markdown)
    }

    private static func yesNo(_ value: Bool) -> String { value ? "Yes" : "No" }

    private static func list<S: Sequence>(_ values: S) -> String where S.Element == String {
        let normalized = Array(Set(values)).sorted()
        return normalized.isEmpty ? "None" : normalized.joined(separator: ", ")
    }

    private static func range(_ values: [Double]) -> String {
        guard let minimum = values.min(), let maximum = values.max() else { return "None" }
        return String(format: "%.3f...%.3f", minimum, maximum)
    }

    private static func isGameControllerConnection(_ event: RemoteEvent) -> Bool {
        if case let .connected(identity) = event {
            return identity.transport == "GameController"
        }
        return false
    }

    private static func isMotion(_ event: RemoteEvent) -> Bool {
        if case .motion = event { true } else { false }
    }

    private static func isBattery(_ event: RemoteEvent) -> Bool {
        if case .battery = event { true } else { false }
    }
}
