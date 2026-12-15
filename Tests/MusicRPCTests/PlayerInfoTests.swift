import Foundation
import Testing
@testable import MusicRPCCore

struct PlayerInfoTests {
    @Test func parsesPlayingNotification() throws {
        let userInfo: [AnyHashable: Any] = [
            "Player State": "Playing",
            "Name": "Bohemian Rhapsody",
            "Artist": "Queen",
            "Album": "A Night at the Opera",
            "Total Time": NSNumber(value: 354_000),
            "PersistentID": NSNumber(value: Int64(-2)),
        ]
        let info = try #require(PlayerInfo(userInfo: userInfo))
        #expect(info.state == .playing)
        #expect(info.title == "Bohemian Rhapsody")
        #expect(info.artist == "Queen")
        #expect(info.album == "A Night at the Opera")
        #expect(info.duration == 354)
        // Same format as AppleScript's `persistent ID`: 16 uppercase hex digits.
        #expect(info.persistentID == "FFFFFFFFFFFFFFFE")
    }

    @Test func parsesStoppedWithoutTrack() throws {
        let info = try #require(PlayerInfo(userInfo: ["Player State": "Stopped"]))
        #expect(info.state == .stopped)
        #expect(info.title == nil)
    }

    @Test func padsShortPersistentID() {
        #expect(PlayerInfo.hexPersistentID(NSNumber(value: 255)) == "00000000000000FF")
        #expect(PlayerInfo.hexPersistentID("a1b2") == "A1B2")
    }

    @Test func rejectsUnknownState() {
        #expect(PlayerInfo(userInfo: ["Player State": "Rewinding"]) == nil)
        #expect(PlayerInfo(userInfo: nil) == nil)
    }
}
