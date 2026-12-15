import AppKit
import MusicRPCCore
import Observation

/// Follows what Music.app plays. Music's notification says *when* something changed;
/// a JXA script (run in `osascript`, off the main thread) says *where* in the track we are.
/// Music.app is never launched by this class.
@MainActor
@Observable
final class MusicWatcher {
    private(set) var track: NowPlaying?
    private(set) var isPlaying = false
    /// Moment `track.position` was measured.
    private(set) var capturedAt = Date()

    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private var driftTimer: Timer?
    @ObservationIgnored private var loggedNotificationKeys = false
    @ObservationIgnored private var loggedScriptError = false
    // At most one script runs at a time (the first one may wait for the permission prompt).
    @ObservationIgnored private var scriptRunning = false
    @ObservationIgnored private var refreshQueued = false
    @ObservationIgnored private var pendingFallback: PlayerInfo?

    nonisolated static let musicBundleID = "com.apple.Music"
    /// Seeking in a track posts no notification: check the position this often while playing.
    private static let driftCheckInterval: TimeInterval = 15

    func start() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main
        ) { [weak self] notification in
            // Extract plain values here: the notification itself is not Sendable.
            let info = PlayerInfo(userInfo: notification.userInfo)
            let keys = (notification.userInfo?.keys.map { "\($0)" } ?? []).sorted()
            MainActor.assumeIsolated { self?.musicNotified(info, keys: keys) }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == MusicWatcher.musicBundleID else { return }
            MainActor.assumeIsolated { self?.update(track: nil, playing: false) }
        }

        driftTimer = Timer.scheduledTimer(withTimeInterval: Self.driftCheckInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying else { return }
                self.requestRefresh()
            }
        }

        requestRefresh()
    }

    // MARK: - Updates

    private func musicNotified(_ info: PlayerInfo?, keys: [String]) {
        if !loggedNotificationKeys {
            loggedNotificationKeys = true
            Log.music.info("Clés de playerInfo : \(keys.joined(separator: ", "), privacy: .public)")
        }
        guard let info else { return }
        if info.state == .stopped {
            update(track: nil, playing: false)
            return
        }
        requestRefresh(fallback: info)
    }

    /// Reads Music's state with the script. `fallback` is used if the script fails
    /// (Automation permission refused).
    private func requestRefresh(fallback: PlayerInfo? = nil) {
        if let fallback { pendingFallback = fallback }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.musicBundleID).isEmpty else {
            pendingFallback = nil
            update(track: nil, playing: false)
            return
        }
        if scriptRunning {
            refreshQueued = true
            return
        }
        scriptRunning = true
        Task { await runScriptUntilUpToDate() }
    }

    private func runScriptUntilUpToDate() async {
        repeat {
            refreshQueued = false
            let fallback = pendingFallback
            pendingFallback = nil
            let result = await Self.runScript()
            // Something changed while the script ran: its answer may be stale, run it again.
            if refreshQueued {
                if pendingFallback == nil { pendingFallback = fallback }
                continue
            }
            apply(result, fallback: fallback)
        } while refreshQueued
        scriptRunning = false
    }

    private func apply(_ result: Result<MusicSnapshot, ScriptError>, fallback: PlayerInfo?) {
        switch result {
        case let .success(snapshot):
            loggedScriptError = false
            update(track: snapshot.nowPlaying, playing: snapshot.isPlaying)
        case let .failure(error):
            if !loggedScriptError {
                loggedScriptError = true
                Log.music.error("Lecture de Music impossible (autorisation Automatisation ?) : \(error.message, privacy: .public)")
            }
            guard let fallback else { return }
            // Make do with the notification alone; the position is only estimated.
            let sameTrack = fallback.persistentID != nil && fallback.persistentID == track?.persistentID
            update(
                track: NowPlaying(
                    title: fallback.title ?? "", artist: fallback.artist ?? "", album: fallback.album ?? "",
                    duration: fallback.duration ?? 0,
                    position: sameTrack ? estimatedPosition() : 0,
                    persistentID: fallback.persistentID
                ),
                playing: fallback.state == .playing
            )
        }
    }

    private func estimatedPosition() -> TimeInterval {
        guard let track else { return 0 }
        return isPlaying ? track.position + Date().timeIntervalSince(capturedAt) : track.position
    }

    private func update(track newTrack: NowPlaying?, playing: Bool) {
        if newTrack?.title != track?.title || newTrack?.persistentID != track?.persistentID
            || (playing && newTrack != nil) != isPlaying {
            let description = newTrack.map { "\($0.title) — \($0.artist) [\(playing ? "lecture" : "pause")]" } ?? "rien"
            Log.music.info("Music : \(description, privacy: .public)")
        }
        track = newTrack
        isPlaying = playing && newTrack != nil
        capturedAt = Date()
        onChange?()
    }

    // MARK: - Script

    struct ScriptError: Error {
        let message: String
    }

    /// Runs `MusicSnapshot.script` in osascript. The Automation prompt, if any, is shown
    /// on behalf of MusicRPC (osascript is its child), without blocking the app.
    private nonisolated static func runScript() async -> Result<MusicSnapshot, ScriptError> {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", "-e", MusicSnapshot.script]
            let output = Pipe()
            let errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            process.terminationHandler = { finished in
                // The output is a few hundred bytes: it never fills the pipe before exit.
                let data = output.fileHandleForReading.readDataToEndOfFile()
                let errorText = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                guard finished.terminationStatus == 0 else {
                    continuation.resume(returning: .failure(ScriptError(
                        message: errorText.trimmingCharacters(in: .whitespacesAndNewlines)
                    )))
                    return
                }
                do {
                    continuation.resume(returning: .success(try MusicSnapshot.parse(data)))
                } catch {
                    continuation.resume(returning: .failure(ScriptError(
                        message: "Réponse illisible : \(String(decoding: data, as: UTF8.self))"
                    )))
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: .failure(ScriptError(message: error.localizedDescription)))
            }
        }
    }
}
