import Foundation
import Testing
@testable import RemoMouseHardware

@Test func ergonomicProfileClampsUnsafeValues() {
    let profile = SiriRemoteErgonomicProfile(
        pointerSpeed: 50,
        scrollSpeed: -2,
        railWidth: 0.8,
        pointerDeadZone: 0,
        dragThreshold: 1,
        tapToClick: true
    ).validated()

    #expect(profile.pointerSpeed == 14)
    #expect(profile.scrollSpeed == 2)
    #expect(profile.railWidth == 0.24)
    #expect(profile.pointerDeadZone == 0.0002)
    #expect(profile.dragThreshold == 0.08)
}

@Test func ergonomicProfileRoundTripsAndRecoversFromUnknownVersion() throws {
    let encoded = try JSONEncoder().encode(SiriRemoteErgonomicProfile.balanced)
    #expect(try JSONDecoder().decode(SiriRemoteErgonomicProfile.self, from: encoded) == .balanced)

    var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    object["schemaVersion"] = 999
    let future = try JSONSerialization.data(withJSONObject: object)
    #expect(SiriRemoteErgonomicProfile.decodeOrDefault(future) == .balanced)
}

@Test func ergonomicPresetsRemainValidAndPhysicalClickIsDefault() {
    for preset in SiriRemoteSpeedPreset.allCases {
        #expect(preset.profile == preset.profile.validated())
    }
    #expect(SiriRemoteErgonomicProfile.balanced.handedness == .right)
    #expect(!SiriRemoteErgonomicProfile.balanced.tapToClick)
}
