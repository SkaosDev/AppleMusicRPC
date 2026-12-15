import Foundation
import MusicRPCCore
import Observation

/// Turns what Music plays into Discord updates: groups bursts of changes,
/// skips updates that would show the same thing, clears on pause.
@MainActor
@Observable
final class PresenceController {
    let watcher = MusicWatcher()
    let hasClientID: Bool
    private(set) var isEnabled: Bool
    private(set) var discordState: DiscordIPC.State = .disconnected
    private(set) var launchAtLogin = LaunchAtLogin.isEnabled

    @ObservationIgnored private let ipc: DiscordIPC?
    @ObservationIgnored private let artwork = ArtworkLookup()
    @ObservationIgnored private var lastSent: Activity?
    @ObservationIgnored private var pending: Task<Void, Never>?

    private static let enabledKey = "PresenceEnabled"
    /// Skipping through tracks must stay under Discord's limit (about 5 updates per 20 s).
    private static let groupingDelay: Duration = .seconds(1)

    init() {
        isEnabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        if let clientID = Config.discordClientID {
            ipc = DiscordIPC(clientID: clientID)
            hasClientID = true
        } else {
            ipc = nil
            hasClientID = false
            Log.presence.error("Aucun Application ID Discord : voir Config.swift")
        }

        ipc?.onStateChange = { [weak self] state in self?.discordStateChanged(state) }
        watcher.onChange = { [weak self] in self?.scheduleUpdate() }
        ipc?.start()
        watcher.start()
    }

    // MARK: - Menu actions

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        if enabled {
            scheduleUpdate(after: .zero)
        } else {
            pending?.cancel()
            clear()
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        LaunchAtLogin.setEnabled(enabled)
        launchAtLogin = LaunchAtLogin.isEnabled
    }

    // MARK: - Menu labels

    var nowPlayingLabel: String {
        guard let track = watcher.track else { return "Rien en lecture" }
        var text = track.artist.isEmpty ? track.title : "\(track.title) — \(track.artist)"
        if text.count > 60 { text = String(text.prefix(59)) + "…" }
        return (watcher.isPlaying ? "♪ " : "⏸ ") + text
    }

    var discordLabel: String {
        guard hasClientID else { return "Discord : Application ID manquant" }
        switch discordState {
        case .ready: return "Discord : connecté"
        case .connecting: return "Discord : connexion…"
        case .disconnected: return "Discord : non détecté"
        }
    }

    // MARK: - Updates

    private func discordStateChanged(_ state: DiscordIPC.State) {
        discordState = state
        if state == .ready {
            // Fresh connection: Discord shows nothing for us yet.
            lastSent = nil
            scheduleUpdate(after: .zero)
        }
    }

    private func scheduleUpdate(after delay: Duration = groupingDelay) {
        pending?.cancel()
        pending = Task { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled else { return }
            await self?.push()
        }
    }

    private func push() async {
        guard isEnabled, watcher.isPlaying, let track = watcher.track else {
            clear()
            return
        }
        guard discordState == .ready else { return } // resent when Discord becomes ready
        let measuredAt = watcher.capturedAt

        let links = await artwork.links(for: track)
        guard !Task.isCancelled else { return } // a newer change superseded this update

        guard let activity = ActivityBuilder.activity(for: track, links: links, now: measuredAt) else {
            clear()
            return
        }
        if let lastSent, lastSent.isSameDisplay(as: activity) { return }
        ipc?.setActivity(activity)
        lastSent = activity
        Log.presence.info("Présence : \(activity.details, privacy: .public) — \(activity.state ?? "", privacy: .public)")
    }

    private func clear() {
        guard lastSent != nil else { return }
        ipc?.setActivity(nil)
        lastSent = nil
        Log.presence.info("Présence effacée")
    }
}
