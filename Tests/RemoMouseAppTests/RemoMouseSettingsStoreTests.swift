import Foundation
import Testing
@testable import RemoMouseApp
import RemoMouseHardware

@MainActor
@Test func settingsStoreSavesValidatedProfileAndReloadsIt() throws {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let url = directory.appending(path: "settings-v1.json")
    let store = RemoMouseSettingsStore(fileURL: url)
    var profile = SiriRemoteErgonomicProfile.balanced
    profile.pointerSpeed = 11

    #expect(store.save(profile))
    #expect(RemoMouseSettingsStore(fileURL: url).profile.pointerSpeed == 11)
    try? FileManager.default.removeItem(at: directory)
}

@MainActor
@Test func settingsStoreRecoversFromCorruptData() throws {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: "settings-v1.json")
    try Data("not-json".utf8).write(to: url)

    #expect(RemoMouseSettingsStore(fileURL: url).profile == .balanced)
    try? FileManager.default.removeItem(at: directory)
}
