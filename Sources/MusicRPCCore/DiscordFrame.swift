import Foundation

/// Opcodes of Discord's local IPC protocol.
public enum DiscordOpcode: UInt32, Sendable {
    case handshake = 0
    case frame = 1
    case close = 2
    case ping = 3
    case pong = 4
}

/// One message on the Discord IPC socket:
/// opcode (UInt32 little-endian) + payload length (UInt32 little-endian) + JSON payload.
public struct DiscordFrame: Equatable, Sendable {
    public enum DecodeError: Error, Equatable {
        case unknownOpcode(UInt32)
        case payloadTooLarge(UInt32)
    }

    static let headerSize = 8
    /// Discord's messages are a few KB at most; anything bigger means we lost sync.
    static let maxPayloadSize: UInt32 = 1 << 20

    public var opcode: DiscordOpcode
    public var payload: Data

    public init(opcode: DiscordOpcode, payload: Data) {
        self.opcode = opcode
        self.payload = payload
    }

    public func encoded() -> Data {
        var data = Data(capacity: Self.headerSize + payload.count)
        Self.appendUInt32LE(opcode.rawValue, to: &data)
        Self.appendUInt32LE(UInt32(payload.count), to: &data)
        data.append(payload)
        return data
    }

    /// Decodes every complete frame at the start of `buffer` and removes them from it.
    /// A trailing partial frame stays in `buffer` until more bytes arrive.
    public static func decodeAll(from buffer: inout Data) throws -> [DiscordFrame] {
        var frames: [DiscordFrame] = []
        // Data slices keep their parent's indices: always count from startIndex.
        var offset = buffer.startIndex
        while buffer.endIndex - offset >= headerSize {
            let rawOpcode = readUInt32LE(buffer, at: offset)
            let length = readUInt32LE(buffer, at: offset + 4)
            guard length <= maxPayloadSize else { throw DecodeError.payloadTooLarge(length) }
            let payloadStart = offset + headerSize
            let frameEnd = payloadStart + Int(length)
            guard frameEnd <= buffer.endIndex else { break }
            guard let opcode = DiscordOpcode(rawValue: rawOpcode) else { throw DecodeError.unknownOpcode(rawOpcode) }
            frames.append(DiscordFrame(opcode: opcode, payload: Data(buffer[payloadStart..<frameEnd])))
            offset = frameEnd
        }
        buffer = Data(buffer[offset...])
        return frames
    }

    private static func appendUInt32LE(_ value: UInt32, to data: inout Data) {
        for shift in stride(from: 0, to: 32, by: 8) {
            data.append(UInt8(truncatingIfNeeded: value >> UInt32(shift)))
        }
    }

    private static func readUInt32LE(_ data: Data, at index: Data.Index) -> UInt32 {
        var value: UInt32 = 0
        for byte in 0..<4 {
            value |= UInt32(data[index + byte]) << UInt32(8 * byte)
        }
        return value
    }
}
