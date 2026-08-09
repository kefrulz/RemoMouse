import Testing
@testable import RemoMouseDomain

@Test func firstGenerationHasUserFacingName() {
    #expect(RemoteGeneration.firstGeneration.displayName == "Siri Remote (1st generation)")
}
