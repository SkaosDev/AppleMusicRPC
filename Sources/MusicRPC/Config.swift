import Foundation
import os

enum Config {
    /// Application ID from https://discord.com/developers/applications (General Information page).
    /// The application's name is what Discord shows after "Listening to".
    static let defaultDiscordClientID = "1582273288766365808"

    /// Can be changed without rebuilding:
    /// `defaults write local.musicrpc DiscordClientID 123456789012345678`
    static var discordClientID: String? {
        let id = (UserDefaults.standard.string(forKey: "DiscordClientID") ?? defaultDiscordClientID)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty ? nil : id
    }

    /// Store used to look up artwork. Defaults to the Mac's region (fr_FR → "fr").
    /// `defaults write local.musicrpc StoreCountry us`
    static var storeCountry: String {
        UserDefaults.standard.string(forKey: "StoreCountry")
            ?? Locale.current.region?.identifier.lowercased()
            ?? "us"
    }
}

enum Log {
    static let discord = Logger(subsystem: "local.musicrpc", category: "discord")
    static let music = Logger(subsystem: "local.musicrpc", category: "music")
    static let presence = Logger(subsystem: "local.musicrpc", category: "presence")
}
