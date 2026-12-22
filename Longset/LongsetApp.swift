import SwiftUI

@main
struct LongsetApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environment(delegate.player)
        }
        .commands { PlayerCommands(delegate: delegate) }
    }
}

struct PlayerCommands: Commands {
    let delegate: AppDelegate
    private var player: Player { delegate.player }

    @AppStorage(Preference.style) private var style = CardStyle.video
    @AppStorage(Preference.floating) private var floating = false
    @AppStorage(Preference.repeats) private var repeats = false

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Find a Mix…") { delegate.showLibrary() }
                .keyboardShortcut("f")
            Button("Open Link from Clipboard") { delegate.openClipboard() }
                .keyboardShortcut("v", modifiers: [.command, .shift])
        }
        CommandMenu("Playback") {
            Button(player.isPlaying ? "Pause" : "Play") { player.toggle() }
            Button("Next") { player.next() }
                .keyboardShortcut(.rightArrow)
            Button("Previous") { player.previous() }
                .keyboardShortcut(.leftArrow)
            Divider()
            Toggle("Repeat", isOn: $repeats)
                .keyboardShortcut("r")
            SleepMenu(player: player)
        }
        CommandGroup(before: .toolbar) {
            Picker("Card", selection: $style) {
                ForEach(Array(CardStyle.allCases.enumerated()), id: \.element) { index, style in
                    Text(style.name).tag(style)
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
            .pickerStyle(.inline)
            SizeMenu(screen: delegate.screen)
            Toggle("Keep on Top", isOn: $floating)
                .keyboardShortcut("t")
            Divider()
        }
        CommandGroup(replacing: .help) {}
    }
}
