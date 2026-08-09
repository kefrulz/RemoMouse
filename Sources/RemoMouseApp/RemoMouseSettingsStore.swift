import Foundation
import Observation
import RemoMouseHardware

@MainActor
@Observable
final class RemoMouseSettingsStore {
    private(set) var profile: SiriRemoteErgonomicProfile
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        if let data = try? Data(contentsOf: self.fileURL) {
            profile = SiriRemoteErgonomicProfile.decodeOrDefault(data)
        } else {
            profile = .balanced
        }
    }

    @discardableResult
    func save(_ profile: SiriRemoteErgonomicProfile) -> Bool {
        let validated = profile.validated()
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(validated)
            try data.write(to: fileURL, options: .atomic)
            self.profile = validated
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func reset() -> Bool {
        save(.balanced)
    }

    private static func defaultFileURL() -> URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        return base
            .appending(path: "RemoMouse", directoryHint: .isDirectory)
            .appending(path: "settings-v1.json")
    }
}
