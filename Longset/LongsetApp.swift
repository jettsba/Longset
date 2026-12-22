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
        // The player is not a scene, so SwiftUI would open the settings on launch instead.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("Keyboard Shortcuts", id: HotkeysView.window) {
            HotkeysView()
                .environment(delegate.hotkeys)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        // Links are for the player, not a reason to open this.
        .handlesExternalEvents(matching: [])
        .commandsRemoved()
    }
}

struct PlayerCommands: Commands {
    let delegate: AppDelegate
    private var player: Player { delegate.player }
    private var hotkeys: Hotkeys { delegate.hotkeys }

    @AppStorage(Preference.style) private var style = CardStyle.video
    @AppStorage(Preference.floating) private var floating = false
    @AppStorage(Preference.repeats) private var repeats = false
    @AppStorage(Preference.endless) private var endless = true

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Longset") { showAbout() }
        }
        CommandGroup(replacing: .newItem) {
            button("Find a Mix…", .find)
            button("Open Link from Clipboard", .openLink)
            button("Add Link from Clipboard to Queue", .queueLink)
        }
        CommandMenu("Playback") {
            button(player.isPlaying ? "Pause" : "Play", .playPause)
            button("Next", .next)
            button("Previous", .previous)
            button("Next Video", .nextVideo)
                .disabled(player.following == nil)
            Divider()
            button(player.isFavorite ? "Remove from Favorites" : "Add to Favorites", .favorite)
                .disabled(player.video == nil)
            Divider()
            Toggle("Repeat", isOn: $repeats)
                .keyboardShortcut(hotkeys[.repeats]?.menu)
            Toggle("Endless Playback", isOn: $endless)
                .keyboardShortcut(hotkeys[.endless]?.menu)
            button("Tracklist", .tracklist)
                .disabled(!player.hasTracks)
            button("Up Next", .upNext)
                .disabled(player.video == nil)
            SleepMenu(player: player)
        }
        CommandGroup(before: .toolbar) {
            Picker("Card", selection: $style) {
                ForEach(CardStyle.allCases) { style in
                    Text(style.name).tag(style)
                        .keyboardShortcut(hotkeys[style.hotkey]?.menu)
                }
            }
            .pickerStyle(.inline)
            SizeMenu(screen: delegate.screen, hotkeys: hotkeys)
            Toggle("Keep on Top", isOn: $floating)
                .keyboardShortcut(hotkeys[.keepOnTop]?.menu)
            Divider()
        }
        CommandGroup(replacing: .help) {}
    }

    private func button(_ title: LocalizedStringKey, _ hotkey: Hotkey) -> some View {
        Button(title) { delegate.perform(hotkey) }
            .keyboardShortcut(hotkeys[hotkey]?.menu)
    }

    private func showAbout() {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.paragraphSpacing = 4
        let credits = NSMutableAttributedString(string: "Crafted by jettsba\nSource code", attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style,
        ])
        for (text, link) in [("jettsba", "https://jettsba.dev"), ("Source code", "https://github.com/jettsba/longset")] {
            credits.addAttribute(.link, value: URL(string: link)!, range: (credits.string as NSString).range(of: text))
        }
        // The empty version leaves out the build number.
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits, .version: ""])
        NSApp.activate()
    }
}
