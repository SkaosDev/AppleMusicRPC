import Foundation

/// Music.app's state as printed (in JSON) by the JXA script `MusicSnapshot.script`.
public struct MusicSnapshot: Decodable, Equatable, Sendable {
    /// "notrunning", "stopped", "playing", "paused", "fast forwarding" or "rewinding".
    public var state: String
    public var position: Double?
    public var title: String?
    public var artist: String?
    public var album: String?
    public var duration: Double?
    public var persistentID: String?

    public static func parse(_ output: Data) throws -> MusicSnapshot {
        try JSONDecoder().decode(MusicSnapshot.self, from: output)
    }

    public var isPlaying: Bool {
        ["playing", "fast forwarding", "rewinding"].contains(state)
    }

    /// The loaded track, playing or paused; nil when nothing is loaded.
    public var nowPlaying: NowPlaying? {
        guard isPlaying || state == "paused", let title else { return nil }
        return NowPlaying(
            title: title,
            artist: artist ?? "",
            album: album ?? "",
            duration: duration ?? 0,
            position: position ?? 0,
            persistentID: persistentID?.uppercased()
        )
    }

    /// JavaScript for Automation, run with `osascript -l JavaScript`.
    /// JSON keeps numbers locale-independent (AppleScript would print "12,5" on a French Mac).
    /// Never launches Music.app: everything is behind `running()`.
    public static let script = """
    (() => {
      const music = Application("com.apple.Music");
      if (!music.running()) return JSON.stringify({ state: "notrunning" });
      const state = music.playerState();
      if (state === "stopped") return JSON.stringify({ state });
      let track;
      try { track = music.currentTrack(); track.name(); }
      catch (e) { return JSON.stringify({ state: "stopped" }); }
      const read = (get) => { try { const v = get(); return v === undefined ? null : v; } catch (e) { return null; } };
      return JSON.stringify({
        state,
        position: read(() => music.playerPosition()),
        title: read(() => track.name()),
        artist: read(() => track.artist()),
        album: read(() => track.album()),
        duration: read(() => track.duration()),
        persistentID: read(() => track.persistentID()),
      });
    })()
    """
}
