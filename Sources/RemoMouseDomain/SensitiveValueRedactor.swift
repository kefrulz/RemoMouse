import CryptoKit
import Foundation

public struct SensitiveValueRedactor: Sendable {
    private let replacements: [(value: String, token: String)]

    public init(sensitiveValues: [String]) {
        replacements = Array(Set(sensitiveValues.filter { !$0.isEmpty }))
            .sorted {
                if $0.count == $1.count { return $0 < $1 }
                return $0.count > $1.count
            }
            .map { value in
                let digest = SHA256.hash(data: Data(value.utf8))
                let prefix = digest.prefix(6).map { String(format: "%02x", $0) }.joined()
                return (value, "<redacted:\(prefix)>")
            }
    }

    public func redact(_ text: String) -> String {
        replacements.reduce(text) { result, replacement in
            result.replacingOccurrences(of: replacement.value, with: replacement.token)
        }
    }
}
