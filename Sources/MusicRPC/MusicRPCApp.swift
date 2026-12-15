import AppKit
import SwiftUI

@main
struct MusicRPCApp: App {
    @State private var controller = PresenceController()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(controller: controller)
        } label: {
            Image(systemName: "music.note")
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuContent: View {
    let controller: PresenceController

    var body: some View {
        Text(controller.nowPlayingLabel)
        Text(controller.discordLabel)
        Divider()
        Toggle("Afficher sur Discord", isOn: Binding(
            get: { controller.isEnabled },
            set: { controller.setEnabled($0) }
        ))
        Toggle("Lancer à l'ouverture de session", isOn: Binding(
            get: { controller.launchAtLogin },
            set: { controller.setLaunchAtLogin($0) }
        ))
        Divider()
        Button("Quitter MusicRPC") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
