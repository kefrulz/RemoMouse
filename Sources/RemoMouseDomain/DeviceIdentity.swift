public enum RemoteGeneration: String, Codable, Sendable {
    case firstGeneration

    public var displayName: String { "Siri Remote (1st generation)" }
}

public struct DeviceIdentity: Codable, Equatable, Sendable {
    public let token: String
    public let generation: RemoteGeneration
    public let transport: String

    public init(token: String, generation: RemoteGeneration, transport: String) {
        self.token = token
        self.generation = generation
        self.transport = transport
    }
}
