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
    @AppStorage(Preference.endless) private var endless = true

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Longset") { showAbout() }
        }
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
            Toggle("Endless Playback", isOn: $endless)
            Button("Up Next") { delegate.showUpNext() }
                .keyboardShortcut("u", modifiers: [.command, .option])
                .disabled(player.video == nil)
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
