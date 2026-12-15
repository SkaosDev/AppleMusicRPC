import Foundation
import Testing
@testable import MusicRPCCore

struct DiscordProtocolTests {
    private func string(_ data: Data) -> String { String(decoding: data, as: UTF8.self) }

    @Test func handshake() {
        #expect(string(DiscordProtocol.handshakePayload(clientID: "123")) == #"{"client_id":"123","v":1}"#)
    }

    @Test func clearActivityOmitsActivity() {
        let payload = DiscordProtocol.setActivityPayload(nil, pid: 42, nonce: "n")
        #expect(string(payload) == #"{"args":{"pid":42},"cmd":"SET_ACTIVITY","nonce":"n"}"#)
    }

    @Test func setActivityKeepsUrlSlashes() throws {
        let track = NowPlaying(title: "Song", artist: "Artist", album: "Album", duration: 10, position: 0, persistentID: nil)
        let links = TrackLinks(artworkURL: URL(string: "https://a.b/c.jpg"), trackURL: nil)
        let activity = try #require(ActivityBuilder.activity(for: track, links: links, now: Date(timeIntervalSince1970: 0)))
        let json = string(DiscordProtocol.setActivityPayload(activity, pid: 1, nonce: "n"))
        #expect(json.contains(#""large_image":"https://a.b/c.jpg""#))
        #expect(json.contains(#""activity":{"#))
    }

    @Test func parsesReady() {
        let payload = Data(#"{"cmd":"DISPATCH","evt":"READY","data":{"v":1}}"#.utf8)
        #expect(DiscordProtocol.event(in: payload) == .ready)
    }

    @Test func parsesCommandError() {
        let payload = Data(#"{"cmd":"SET_ACTIVITY","evt":"ERROR","data":{"code":4000,"message":"bad"}}"#.utf8)
        #expect(DiscordProtocol.event(in: payload) == .error(code: 4000, message: "bad"))
    }

    @Test func parsesCloseReason() {
        let payload = Data(#"{"code":4000,"message":"Invalid Client ID"}"#.utf8)
        #expect(DiscordProtocol.event(in: payload) == .error(code: 4000, message: "Invalid Client ID"))
    }

    @Test func otherEventsAreReportedAsIs() {
        let payload = Data(#"{"cmd":"SET_ACTIVITY","evt":null,"data":{}}"#.utf8)
        #expect(DiscordProtocol.event(in: payload) == .other(cmd: "SET_ACTIVITY", evt: nil))
    }

    @Test func garbageIsNil() {
        #expect(DiscordProtocol.event(in: Data("not json".utf8)) == nil)
    }
}
