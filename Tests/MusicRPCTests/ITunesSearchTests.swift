import Foundation
import Testing
@testable import MusicRPCCore

struct ITunesSearchTests {
    @Test func buildsSearchURL() throws {
        let url = try #require(ITunesSearch.searchURL(title: "Bohemian Rhapsody", artist: "Queen", country: "fr"))
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(url.host == "itunes.apple.com")
        #expect(query["term"] == "Queen Bohemian Rhapsody")
        #expect(query["entity"] == "song")
        #expect(query["country"] == "fr")
    }

    private let sample = Data("""
    {"resultCount":3,"results":[
      {"trackName":"Somebody to Love","artistName":"Queen","collectionName":"A Day at the Races",
       "artworkUrl100":"https://x/wrong/100x100bb.jpg","trackViewUrl":"https://music.apple.com/wrong"},
      {"trackName":"Bohemian Rhapsody (Remastered 2011)","artistName":"Queen","collectionName":"A Night at the Opera",
       "artworkUrl100":"https://x/right/100x100bb.jpg","trackViewUrl":"https://music.apple.com/right"},
      {"trackName":"Bohemian Rhapsody","artistName":"Panic! at the Disco","collectionName":"Covers",
       "artworkUrl100":"https://x/cover/100x100bb.jpg","trackViewUrl":"https://music.apple.com/cover"}
    ]}
    """.utf8)

    @Test func picksMatchingTrackAndUpscalesArtwork() throws {
        let links = try #require(try ITunesSearch.bestLinks(
            in: sample, title: "Bohemian Rhapsody", artist: "Queen", album: "A Night at the Opera"
        ))
        #expect(links.artworkURL?.absoluteString == "https://x/right/512x512bb.jpg")
        #expect(links.trackURL?.absoluteString == "https://music.apple.com/right")
    }

    @Test func ignoresAccentsAndCase() throws {
        let data = Data("""
        {"results":[{"trackName":"Déjà Vu","artistName":"BEYONCÉ","collectionName":"B'Day",
          "artworkUrl100":"https://x/a/100x100bb.jpg","trackViewUrl":"https://t"}]}
        """.utf8)
        let links = try ITunesSearch.bestLinks(in: data, title: "deja vu", artist: "Beyonce", album: "")
        #expect(links?.trackURL?.absoluteString == "https://t")
    }

    @Test func refusesOtherArtistsSong() throws {
        let links = try ITunesSearch.bestLinks(in: sample, title: "Bohemian Rhapsody", artist: "The Muppets", album: "")
        #expect(links == nil)
    }

    @Test func noResultsIsNil() throws {
        #expect(try ITunesSearch.bestLinks(in: Data(#"{"resultCount":0,"results":[]}"#.utf8), title: "a", artist: "b", album: "") == nil)
    }

    @Test func invalidJSONThrows() {
        #expect(throws: (any Error).self) {
            try ITunesSearch.bestLinks(in: Data("<html>".utf8), title: "a", artist: "b", album: "")
        }
    }
}
