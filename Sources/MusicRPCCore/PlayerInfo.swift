import Foundation

/// Content of the `com.apple.Music.playerInfo` distributed notification,
/// posted by Music.app on every track change, play and pause.
public struct PlayerInfo: Equatable, Sendable {
    public enum State: String, Sendable {
        case playing = "Playing"
        case paused = "Paused"
        case stopped = "Stopped"
    }

    public var state: State
    public var title: String?
    public var artist: String?
    public var album: String?
    /// Seconds.
    public var duration: TimeInterval?
    /// 16 uppercase hex digits, comparable with AppleScript's `persistent ID`.
    public var persistentID: String?

    public init?(userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo,
              let rawState = info["Player State"] as? String,
              let state = State(rawValue: rawState)
        else { return nil }

        self.state = state
        title = info["Name"] as? String
        artist = info["Artist"] as? String
        album = info["Album"] as? String
        if let milliseconds = (info["Total Time"] as? NSNumber)?.doubleValue {
            duration = milliseconds / 1000
        }
        persistentID = (info["PersistentID"] ?? info["Persistent ID"]).flatMap(Self.hexPersistentID)
    }

    /// The notification gives the ID as a signed 64-bit number; AppleScript as a hex string.
    static func hexPersistentID(_ value: Any) -> String? {
        if let number = value as? NSNumber {
            let hex = String(UInt64(bitPattern: number.int64Value), radix: 16, uppercase: true)
            return String(repeating: "0", count: max(0, 16 - hex.count)) + hex
        }
        if let string = value as? String, !string.isEmpty {
            return string.uppercased()
        }
        return nil
    }
}
