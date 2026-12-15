import Foundation

/// The `activity` object sent with SET_ACTIVITY. Nil fields are left out of the JSON.
public struct Activity: Encodable, Equatable, Sendable {
    public struct Timestamps: Encodable, Equatable, Sendable {
        /// Unix time in milliseconds.
        public var start: Int64
        public var end: Int64?

        public init(start: Int64, end: Int64?) {
            self.start = start
            self.end = end
        }
    }

    public struct Assets: Encodable, Equatable, Sendable {
        public var largeImage: String
        public var largeText: String?

        public init(largeImage: String, largeText: String?) {
            self.largeImage = largeImage
            self.largeText = largeText
        }

        enum CodingKeys: String, CodingKey {
            case largeImage = "large_image"
            case largeText = "large_text"
        }
    }

    public struct Button: Encodable, Equatable, Sendable {
        public var label: String
        public var url: String

        public init(label: String, url: String) {
            self.label = label
            self.url = url
        }
    }

    /// 2 = "Listening to …".
    public var type: Int
    /// 1 = the member list shows `state` (the artist) instead of the application name.
    public var statusDisplayType: Int
    public var details: String
    public var state: String?
    public var timestamps: Timestamps?
    public var assets: Assets?
    public var buttons: [Button]?

    enum CodingKeys: String, CodingKey {
        case type
        case statusDisplayType = "status_display_type"
        case details, state, timestamps, assets, buttons
    }

    /// True when Discord would show the same thing: same texts and images, and a progress bar
    /// whose start differs by at most `toleranceMs` (measuring the position is never exact).
    public func isSameDisplay(as other: Activity, toleranceMs: Int64 = 3000) -> Bool {
        guard type == other.type,
              statusDisplayType == other.statusDisplayType,
              details == other.details,
              state == other.state,
              assets == other.assets,
              buttons == other.buttons
        else { return false }

        switch (timestamps, other.timestamps) {
        case (nil, nil):
            return true
        case let (mine?, theirs?):
            let myLength = mine.end.map { $0 - mine.start }
            let theirLength = theirs.end.map { $0 - theirs.start }
            return myLength == theirLength && abs(mine.start - theirs.start) <= toleranceMs
        default:
            return false
        }
    }
}
