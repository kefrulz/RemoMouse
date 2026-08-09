import Foundation
import Testing
@testable import RemoMouseDomain

@Test func touchEventRoundTripsThroughJSON() throws {
    let event = RemoteEvent.touch(.init(
        timestampNanoseconds: 42,
        x: 0.25,
        y: -0.75,
        phase: .moved
    ))

    let data = try JSONEncoder().encode(event)

    #expect(try JSONDecoder().decode(RemoteEvent.self, from: data) == event)
}

@Test(arguments: [
    RemoteEvent.connected(.init(
        token: "device-1",
        generation: .firstGeneration,
        transport: "GameController"
    )),
    .disconnected(reason: "remote slept"),
    .button(timestampNanoseconds: 10, button: .menu, isPressed: true),
    .motion(.init(
        timestampNanoseconds: 11,
        gravityX: 0.1,
        gravityY: 0.2,
        gravityZ: 0.3,
        rotationX: 1.1,
        rotationY: 1.2,
        rotationZ: 1.3
    )),
    .battery(timestampNanoseconds: 12, percentage: 75),
])
func remoteEventCasesRoundTrip(event: RemoteEvent) throws {
    let data = try JSONEncoder().encode(event)
    #expect(try JSONDecoder().decode(RemoteEvent.self, from: data) == event)
}
