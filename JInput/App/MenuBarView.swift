import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            appState.translateSelection()
        } label: {
            Label(
                appState.isTranslating ? "Translating…" : "Translate Selection to Japanese",
                systemImage: "character.ja"
            )
        }
        .keyboardShortcut("j", modifiers: [.command, .shift])
        .disabled(appState.isTranslating)

        Divider()

        Picker("Current Tone", selection: $settings.defaultTone) {
            ForEach(Tone.allCases) { tone in
                Text(tone.displayName).tag(tone)
            }
        }

        Toggle("Auto Paste", isOn: $settings.autoPasteEnabled)

        if let preview = appState.lastResultPreview {
            Divider()
            Text("Last: \(preview)")
            Button("Copy Last Result") {
                appState.copyLastResult()
            }
        }

        Divider()
        Text(appState.statusMessage)

        Divider()
        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        .keyboardShortcut(",", modifiers: .command)

        Button("Quit J-Input") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
