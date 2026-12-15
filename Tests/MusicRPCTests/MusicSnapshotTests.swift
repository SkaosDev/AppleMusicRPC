import Foundation
import Testing
@testable import MusicRPCCore

struct MusicSnapshotTests {
    @Test func parsesPlayingTrack() throws {
        let output = Data("""
        {"state":"playing","position":61.5,"title":"Bohemian Rhapsody","artist":"Queen",\
        "album":"A Night at the Opera","duration":354.3,"persistentID":"a1b2c3d4e5f60708"}

        """.utf8) // osascript ends its output with a newline
        let snapshot = try MusicSnapshot.parse(output)
        #expect(snapshot.isPlaying)
        #expect(snapshot.nowPlaying == NowPlaying(
            title: "Bohemian Rhapsody", artist: "Queen", album: "A Night at the Opera",
            duration: 354.3, position: 61.5, persistentID: "A1B2C3D4E5F60708"
        ))
    }

    @Test func pausedTrackIsLoadedButNotPlaying() throws {
        let snapshot = try MusicSnapshot.parse(Data(#"{"state":"paused","position":3,"title":"A","artist":"B","album":"C","duration":10}"#.utf8))
        #expect(!snapshot.isPlaying)
        #expect(snapshot.nowPlaying?.title == "A")
    }

    @Test func fastForwardingCountsAsPlaying() throws {
        let snapshot = try MusicSnapshot.parse(Data(#"{"state":"fast forwarding","title":"A"}"#.utf8))
        #expect(snapshot.isPlaying)
        #expect(snapshot.nowPlaying?.position == 0)
    }

    @Test func notRunningOrStoppedHasNoTrack() throws {
        #expect(try MusicSnapshot.parse(Data(#"{"state":"notrunning"}"#.utf8)).nowPlaying == nil)
        #expect(try MusicSnapshot.parse(Data(#"{"state":"stopped"}"#.utf8)).nowPlaying == nil)
    }

    @Test func garbageThrows() {
        #expect(throws: (any Error).self) { try MusicSnapshot.parse(Data("execution error".utf8)) }
    }
}
