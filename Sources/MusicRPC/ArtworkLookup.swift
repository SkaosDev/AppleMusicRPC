import Foundation
import MusicRPCCore

/// iTunes Search API lookups, cached for the app's lifetime.
@MainActor
final class ArtworkLookup {
    /// A stored nil means "searched, nothing fits": not searched again.
    private var cache: [String: TrackLinks?] = [:]
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        return URLSession(configuration: configuration)
    }()

    func links(for track: NowPlaying) async -> TrackLinks? {
        let key = "\(track.artist)\u{1F}\(track.title)"
        if let cached = cache[key] { return cached }

        guard let url = ITunesSearch.searchURL(title: track.title, artist: track.artist, country: Config.storeCountry) else {
            return nil
        }
        do {
            let (data, response) = try await session.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let links = try ITunesSearch.bestLinks(in: data, title: track.title, artist: track.artist, album: track.album)
            cache[key] = .some(links)
            if links == nil {
                Log.presence.info("Pas de pochette trouvée pour « \(track.title, privacy: .public) »")
            }
            return links
        } catch {
            // Network trouble: not cached, the next update tries again.
            Log.presence.error("Recherche iTunes impossible : \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
