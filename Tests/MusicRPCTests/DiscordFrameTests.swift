import Foundation
import Testing
@testable import MusicRPCCore

struct DiscordFrameTests {
    @Test func encodesHeaderAsLittleEndian() {
        let frame = DiscordFrame(opcode: .frame, payload: Data("{}".utf8))
        #expect([UInt8](frame.encoded()) == [1, 0, 0, 0, 2, 0, 0, 0, 0x7B, 0x7D])
    }

    @Test func roundTrips() throws {
        let original = DiscordFrame(opcode: .handshake, payload: Data(#"{"v":1}"#.utf8))
        var buffer = original.encoded()
        #expect(try DiscordFrame.decodeAll(from: &buffer) == [original])
        #expect(buffer.isEmpty)
    }

    @Test func keepsIncompleteFrameUntilTheRestArrives() throws {
        let encoded = DiscordFrame(opcode: .frame, payload: Data("hello".utf8)).encoded()

        var buffer = Data(encoded.prefix(6)) // header not even complete
        #expect(try DiscordFrame.decodeAll(from: &buffer).isEmpty)
        #expect(buffer.count == 6)

        buffer.append(encoded.dropFirst(6).prefix(4)) // header complete, payload partial
        #expect(try DiscordFrame.decodeAll(from: &buffer).isEmpty)

        buffer.append(encoded.dropFirst(10))
        let frames = try DiscordFrame.decodeAll(from: &buffer)
        #expect(frames.map(\.payload) == [Data("hello".utf8)])
        #expect(buffer.isEmpty)
    }

    @Test func decodesSeveralFramesAndKeepsTheTail() throws {
        let ping = DiscordFrame(opcode: .ping, payload: Data("a".utf8))
        let frame = DiscordFrame(opcode: .frame, payload: Data("bc".utf8))
        var buffer = ping.encoded() + frame.encoded() + Data([3, 0])
        #expect(try DiscordFrame.decodeAll(from: &buffer) == [ping, frame])
        #expect([UInt8](buffer) == [3, 0])
    }

    @Test func worksOnSlicesThatDoNotStartAtZero() throws {
        let frame = DiscordFrame(opcode: .pong, payload: Data("x".utf8))
        var buffer = (Data([0xFF]) + frame.encoded()).dropFirst()
        #expect(buffer.startIndex == 1)
        #expect(try DiscordFrame.decodeAll(from: &buffer) == [frame])
    }

    @Test func rejectsUnknownOpcode() {
        var buffer = Data([9, 0, 0, 0, 0, 0, 0, 0])
        #expect(throws: DiscordFrame.DecodeError.unknownOpcode(9)) {
            try DiscordFrame.decodeAll(from: &buffer)
        }
    }

    @Test func rejectsAbsurdPayloadLength() {
        var buffer = Data([1, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0x7F])
        #expect(throws: DiscordFrame.DecodeError.payloadTooLarge(0x7FFF_FFFF)) {
            try DiscordFrame.decodeAll(from: &buffer)
        }
    }
}
