import Foundation

public struct SiriRemoteTouch: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let pressure: UInt8

    public var isContact: Bool { pressure > 0 }
}

public struct SiriRemoteFrame: Equatable, Sendable {
    public let buttonMask: UInt8
    public let touch: SiriRemoteTouch?
}

public enum SiriRemoteReportDecoder {
    public static func decode(_ data: Data) -> SiriRemoteFrame? {
        let bytes = Array(data)
        guard !bytes.isEmpty else { return nil }

        if bytes.count == 2, bytes[0] == 0xFA {
            return SiriRemoteFrame(buttonMask: bytes[1], touch: nil)
        }

        let offset: Int
        if bytes.count >= 13, bytes[2] == 50 {
            offset = 0
        } else if bytes.count >= 14, bytes[3] == 50 {
            offset = 1
        } else {
            return nil
        }

        let buttonMask = bytes[offset + 1]
        let finger = offset + 6
        let x = Double(Int(bytes[finger]) + 255 * Int(bytes[finger + 1] & 0x07) - 230) / 15
        let wrappedY = (bytes[finger + 2] & 0x80) != 0
            ? Int(bytes[finger + 2])
            : Int(bytes[finger + 2]) + 255
        let y = Double(wrappedY - 188)
        let pressure = bytes[finger + 5]

        return SiriRemoteFrame(
            buttonMask: buttonMask,
            touch: SiriRemoteTouch(x: x, y: y, pressure: pressure)
        )
    }
}
