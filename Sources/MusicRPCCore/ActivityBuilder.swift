import Foundation

/// What Music.app is playing, with the position measured at a known moment.
public struct NowPlaying: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    /// Seconds; 0 when unknown (radio streams).
    public var duration: TimeInterval
    /// Seconds into the track.
    public var position: TimeInterval
    /// 16 uppercase hex digits, as AppleScript's `persistent ID`.
    public var persistentID: String?

    public init(title: String, artist: String, album: String, duration: TimeInterval,
                position: TimeInterval, persistentID: String?) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.position = position
        self.persistentID = persistentID
    }
}

/// Catalogue links found for a track.
public struct TrackLinks: Equatable, Sendable {
    public var artworkURL: URL?
    public var trackURL: URL?

    public init(artworkURL: URL?, trackURL: URL?) {
        self.artworkURL = artworkURL
        self.trackURL = trackURL
    }
}

public enum ActivityBuilder {
    public static let listenButtonLabel = "Écouter sur Apple Music"
    static let maxTextLength = 128
    static let maxURLLength = 512

    /// `now` is the moment `track.position` was measured.
    public static func activity(for track: NowPlaying, links: TrackLinks?, now: Date) -> Activity? {
        guard let details = discordText(track.title) else { return nil }

        let startMs = Int64(((now.timeIntervalSince1970 - max(0, track.position)) * 1000).rounded())
        let endMs: Int64? = track.duration > 0 ? startMs + Int64((track.duration * 1000).rounded()) : nil

        // Cover only, no album name: the card shows title, artist and progress.
        var assets: Activity.Assets?
        if let artwork = links?.artworkURL?.absoluteString, artwork.utf16.count <= maxURLLength {
            assets = Activity.Assets(largeImage: artwork, largeText: nil)
        }

        // `state` is also what the member list shows (status_display_type 1): "by XG".
        let artist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let state = artist.isEmpty ? nil : discordText("by \(artist)")

        var buttons: [Activity.Button]?
        if let url = links?.trackURL?.absoluteString, url.utf16.count <= maxURLLength {
            buttons = [Activity.Button(label: listenButtonLabel, url: url)]
        }

        return Activity(
            type: 2,
            statusDisplayType: 1,
            details: details,
            state: state,
            timestamps: Activity.Timestamps(start: startMs, end: endMs),
            assets: assets,
            buttons: buttons
        )
    }

    /// Discord rejects texts under 2 characters and over 128 (counted in UTF-16).
    /// Returns nil for an empty text.
    public static func discordText(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.utf16.count < 2 {
            // U+2800 (braille blank) shows as a space but is not trimmed by Discord.
            return text + "\u{2800}"
        }
        guard text.utf16.count > maxTextLength else { return text }

        let ellipsis = "…"
        var result = ""
        var length = 0
        for character in text {
            let size = character.utf16.count
            if length + size > maxTextLength - ellipsis.utf16.count { break }
            result.append(character)
            length += size
        }
        return result + ellipsis
    }
}
