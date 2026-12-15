import Foundation
import Testing
@testable import MusicRPCCore

struct ActivityBuilderTests {
    let track = NowPlaying(
        title: "Bohemian Rhapsody", artist: "Queen", album: "A Night at the Opera",
        duration: 354, position: 60, persistentID: "ABC"
    )
    let now = Date(timeIntervalSince1970: 1_000_000)
    let links = TrackLinks(
        artworkURL: URL(string: "https://is1-ssl.mzstatic.com/image/512x512bb.jpg"),
        trackURL: URL(string: "https://music.apple.com/fr/album/x/1?i=2")
    )

    @Test func buildsListeningActivity() throws {
        let activity = try #require(ActivityBuilder.activity(for: track, links: links, now: now))
        #expect(activity.type == 2)
        #expect(activity.statusDisplayType == 1)
        #expect(activity.details == "Bohemian Rhapsody")
        // Shown in the member list too: "by Queen" reads better than a bare "Queen".
        #expect(activity.state == "by Queen")
        #expect(activity.timestamps == .init(start: 999_940_000, end: 1_000_294_000))
        // Cover only: Clément wants title, artist and progress, not the album name.
        #expect(activity.assets == .init(
            largeImage: "https://is1-ssl.mzstatic.com/image/512x512bb.jpg",
            largeText: nil
        ))
        #expect(activity.buttons == [.init(label: "Écouter sur Apple Music", url: "https://music.apple.com/fr/album/x/1?i=2")])
    }

    @Test func withoutLinksHasNoImageNorButton() throws {
        let activity = try #require(ActivityBuilder.activity(for: track, links: nil, now: now))
        #expect(activity.assets == nil)
        #expect(activity.buttons == nil)
    }

    @Test func unknownDurationHasNoEnd() throws {
        var radio = track
        radio.duration = 0
        let activity = try #require(ActivityBuilder.activity(for: radio, links: nil, now: now))
        #expect(activity.timestamps == .init(start: 999_940_000, end: nil))
    }

    @Test func emptyTitleGivesNoActivity() {
        var blank = track
        blank.title = "   "
        #expect(ActivityBuilder.activity(for: blank, links: nil, now: now) == nil)
    }

    @Test func emptyArtistIsOmitted() throws {
        var noArtist = track
        noArtist.artist = ""
        #expect(try #require(ActivityBuilder.activity(for: noArtist, links: nil, now: now)).state == nil)
    }

    @Test func padsOneCharacterText() {
        #expect(ActivityBuilder.discordText("7")?.utf16.count == 2)
        #expect(ActivityBuilder.discordText("7")?.hasPrefix("7") == true)
    }

    @Test func truncatesLongText() throws {
        let long = String(repeating: "é", count: 300)
        let text = try #require(ActivityBuilder.discordText(long))
        #expect(text.utf16.count == 128)
        #expect(text.hasSuffix("…"))
    }

    @Test func truncationNeverSplitsAnEmoji() throws {
        let long = String(repeating: "a", count: 126) + "🎸🎸🎸"
        let text = try #require(ActivityBuilder.discordText(long))
        #expect(text.utf16.count <= 128)
        #expect(text == String(repeating: "a", count: 126) + "…")
    }

    @Test func encodesSnakeCaseAndOmitsNils() throws {
        let activity = try #require(ActivityBuilder.activity(for: track, links: nil, now: now))
        let json = String(decoding: try JSONEncoder().encode(activity), as: UTF8.self)
        #expect(json.contains(#""status_display_type":1"#))
        #expect(!json.contains("assets"))
        #expect(!json.contains("buttons"))
    }

    @Test func sameDisplayToleratesSmallClockDrift() throws {
        let a = try #require(ActivityBuilder.activity(for: track, links: links, now: now))
        let b = try #require(ActivityBuilder.activity(for: track, links: links, now: now.addingTimeInterval(2)))
        let c = try #require(ActivityBuilder.activity(for: track, links: links, now: now.addingTimeInterval(5)))
        #expect(a.isSameDisplay(as: b))
        #expect(!a.isSameDisplay(as: c))
    }

    @Test func differentTrackIsNotSameDisplay() throws {
        var other = track
        other.title = "Under Pressure"
        let a = try #require(ActivityBuilder.activity(for: track, links: links, now: now))
        let b = try #require(ActivityBuilder.activity(for: other, links: links, now: now))
        #expect(!a.isSameDisplay(as: b))
    }
}
