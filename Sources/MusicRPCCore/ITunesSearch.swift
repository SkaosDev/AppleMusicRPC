import Foundation

/// Finds a track's artwork and Apple Music link with the public iTunes Search API.
/// Music.app only hands out artwork as raw image data; Discord needs a URL.
public enum ITunesSearch {
    public static func searchURL(title: String, artist: String, country: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/search"
        components.queryItems = [
            URLQueryItem(name: "term", value: "\(artist) \(title)"),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "5"),
            URLQueryItem(name: "country", value: country),
        ]
        return components.url
    }

    /// Returns the links of the best result by the same artist, or nil when no result fits.
    /// Throws when `data` is not a search response.
    public static func bestLinks(in data: Data, title: String, artist: String, album: String) throws -> TrackLinks? {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let wanted = (title: normalized(title), artist: normalized(artist), album: normalized(album))

        var best: (score: Int, result: Response.Result)?
        for result in response.results {
            // A different artist's song would show the wrong cover: worse than no cover.
            guard looselyEqual(normalized(result.artistName ?? ""), wanted.artist) else { continue }
            var score = 1
            if looselyEqual(normalized(result.trackName ?? ""), wanted.title) { score += 4 }
            if looselyEqual(normalized(result.collectionName ?? ""), wanted.album) { score += 2 }
            if best == nil || score > best!.score { best = (score, result) }
        }
        guard let match = best?.result else { return nil }

        let artwork = match.artworkUrl100
            .map { $0.replacingOccurrences(of: "100x100bb", with: "512x512bb") }
            .flatMap(URL.init(string:))
        let track = match.trackViewUrl.flatMap(URL.init(string:))
        guard artwork != nil || track != nil else { return nil }
        return TrackLinks(artworkURL: artwork, trackURL: track)
    }

    private struct Response: Decodable {
        struct Result: Decodable {
            let trackName: String?
            let artistName: String?
            let collectionName: String?
            let artworkUrl100: String?
            let trackViewUrl: String?
        }

        let results: [Result]
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "Bohemian Rhapsody" matches "Bohemian Rhapsody (Remastered 2011)", and "Queen" matches "Queen & David Bowie".
    private static func looselyEqual(_ a: String, _ b: String) -> Bool {
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a == b || a.contains(b) || b.contains(a)
    }
}
