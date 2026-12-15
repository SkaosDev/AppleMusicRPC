import ServiceManagement

/// "Open at login", as listed in System Settings › General › Login Items.
@MainActor
enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Log.presence.error("Ouverture de session : \(error.localizedDescription, privacy: .public)")
        }
    }
}
