import RemoMouseDomain

public protocol RemoteTransport: Sendable {
    var name: String { get }
    func capabilities() async throws -> CapabilityReport
    func events() async -> AsyncThrowingStream<RemoteEvent, any Error>
    func stop() async
}
