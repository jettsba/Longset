import SwiftUI

struct SettingsView: View {
    @Environment(Player.self) private var player
    @AppStorage(Preference.style) private var style = CardStyle.video
    @AppStorage(Preference.shape) private var shape = CardShape.wide
    @AppStorage(Preference.ambient) private var ambient = true
    @AppStorage(Preference.floating) private var floating = false
    @AppStorage(Preference.resume) private var resume = true
    @AppStorage(Preference.endless) private var endless = true
    @AppStorage(Preference.blocksAds) private var blocksAds = true
    @Environment(\.openWindow) private var openWindow
    @State private var showsHidden = false

    var body: some View {
        Form {
            Section("Card") {
                HStack(spacing: 16) {
                    ForEach(CardStyle.allCases) { option in
                        StyleTile(style: option, artwork: player.artwork, isSelected: option == style) { style = option }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                Picker("Shape", selection: $shape) {
                    ForEach(CardShape.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(style == .vinyl)
                Toggle("Background in the colors of the video", isOn: $ambient)
            }
            Section("Player") {
                Toggle("Keep on top of other windows", isOn: $floating)
                Toggle("Continue long videos where you left off", isOn: $resume)
                Toggle(isOn: $endless) {
                    Text("Endless playback")
                    Text("When the video and the queue end, a similar one starts.")
                }
                LabeledContent("Not suggested") {
                    Button("Show…") { showsHidden = true }.disabled(player.hidden.isEmpty)
                }
                Toggle("Block ads", isOn: $blocksAds)
                    .onChange(of: blocksAds) { player.applyAdBlocking() }
            }
            Section {
                LabeledContent("Keyboard shortcuts") {
                    Button("Customize…") { openWindow(id: HotkeysView.window) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .background(FocusReset())
        .sheet(isPresented: $showsHidden) { HiddenView() }
    }
}

/// Videos and channels kept out of the suggestions, with a way back for each.
private struct HiddenView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Form {
                if !player.hidden.channels.isEmpty {
                    Section("Channels") {
                        ForEach(player.hidden.channels, id: \.self) { channel in
                            row(channel) { player.toggleHidden(channel: channel) }
                        }
                    }
                }
                if !player.hidden.videos.isEmpty {
                    Section("Videos") {
                        ForEach(player.hidden.videos) { video in
                            row(video.title) { player.toggleHidden(video) }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 380, height: 360)
        .background(FocusReset())
        .onChange(of: player.hidden.isEmpty) { if player.hidden.isEmpty { dismiss() } }
    }

    private func row(_ title: String, bringBack: @escaping () -> Void) -> some View {
        LabeledContent {
            Button("Suggest Again", action: bringBack)
        } label: {
            Text(title).lineLimit(1)
        }
    }
}

/// With keyboard navigation on, macOS opens a window with its first control focused.
/// Here nothing is until Tab is pressed.
struct FocusReset: NSViewRepresentable {
    final class Probe: NSView {
        private var observers: [NSObjectProtocol] = []
        private var isFresh = true

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            isFresh = true
            // Left open on another desktop, it comes to the user and does not take them there.
            if !window.isSheet { window.collectionBehavior.insert(.moveToActiveSpace) }
            observe(NSWindow.didBecomeKeyNotification, of: window) { $0.clear() }
            observe(NSWindow.willCloseNotification, of: window) { $0.isFresh = true }
            if window.isKeyWindow { clear() }
        }

        private func observe(_ name: Notification.Name, of window: NSWindow, action: @escaping @MainActor (Probe) -> Void) {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { action(self) } }
            })
        }

        private func clear() {
            guard isFresh else { return }
            isFresh = false
            // After the window has picked its first control.
            DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(nil) }
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}

private struct StyleTile: View {
    let style: CardStyle
    let artwork: Artwork?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                preview
                    .frame(width: 88, height: 88)
                    .padding(4)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(Color.accentColor, lineWidth: 3)
                            .opacity(isSelected ? 1 : 0)
                    }
                Text(style.name).fontWeight(isSelected ? .semibold : .regular)
            }
            .contentShape(Rectangle())
            .contentShape(.focusEffect, .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var preview: some View {
        switch style {
        case .video:
            picture.overlay {
                Image(systemName: "play.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.black.opacity(0.45), in: .circle)
            }
            .clipShape(.rect(cornerRadius: 10))
        case .cover:
            picture.clipShape(.rect(cornerRadius: 10))
        case .vinyl:
            Circle().fill(Color(white: 0.07))
                .overlay {
                    ForEach(1..<6) { ring in
                        Circle().strokeBorder(.white.opacity(0.1), lineWidth: 0.5).padding(Double(ring) * 4.5)
                    }
                }
                .overlay { picture.clipShape(.circle).padding(27) }
                .overlay { Circle().fill(Color(white: 0.07)).frame(width: 5) }
        }
    }

    @ViewBuilder private var picture: some View {
        if let artwork {
            Image(nsImage: artwork.square).resizable()
        } else {
            LinearGradient(colors: [.orange, .pink, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
