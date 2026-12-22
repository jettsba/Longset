import SwiftUI

struct PlayerView: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen
    @Environment(\.colorScheme) private var systemScheme
    @AppStorage(Preference.style) private var style = CardStyle.video
    @AppStorage(Preference.shape) private var shape = CardShape.wide
    @AppStorage(Preference.ambient) private var ambient = true
    @State private var isTargeted = false

    var body: some View {
        GeometryReader { geometry in
            let layout = PlayerLayout(size: geometry.size, style: style, shape: shape)
            // Text over a picture is white, over the plain window it follows the system.
            let isDark = player.artwork != nil && (ambient || (layout.form == .tile && style != .vinyl))
            ZStack(alignment: .topLeading) {
                Backdrop(artwork: ambient ? player.artwork : nil)
                    .gesture(WindowDragGesture())

                Group {
                    // One card for all forms, so it travels between them instead of blinking.
                    Group {
                        if player.video == nil {
                            EmptyCard(cornerRadius: layout.cornerRadius)
                        } else {
                            CardView(style: style, cornerRadius: layout.cornerRadius, settles: layout.form == .tower || layout.form == .stage)
                        }
                    }
                    .frame(width: layout.card.width, height: layout.card.height)
                    .offset(x: layout.card.minX, y: layout.card.minY)

                    controls(layout)
                        .frame(width: layout.controls.width, height: layout.controls.height)
                        .offset(x: layout.controls.minX, y: layout.controls.minY)

                    if layout.form == .tower || layout.form == .stage {
                        TopBar().frame(width: geometry.size.width)
                    }
                }
                .opacity(screen.panel == nil ? 1 : 0)
                .allowsHitTesting(screen.panel == nil)
                .accessibilityHidden(screen.panel != nil)

                if let panel = screen.panel {
                    Group {
                        switch panel {
                        case .library: LibraryView()
                        case .tracks: TracksView()
                        case .upNext: UpNextView()
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if isTargeted {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(.tint, lineWidth: 3)
                        .padding(6)
                        .allowsHitTesting(false)
                }
            }
            .animation(.spring(duration: 0.35, bounce: 0.1), value: layout.form)
            .environment(\.colorScheme, isDark ? .dark : systemScheme)
            .animation(.easeInOut(duration: 0.4), value: isDark)
            .onChange(of: layout.form, initial: true) { screen.form = layout.form }
            .onChange(of: layout.card.height > 420, initial: true) { player.showsLargePicture = layout.card.height > 420 }
        }
        .ignoresSafeArea()
        // The keys drive the player here, not the buttons, so a focus ring would only mislead.
        .focusEffectDisabled()
        .contextMenu { PlayerMenu() }
        .onHover { screen.isHovered = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { VideoLink($0.absoluteString) != nil }) else { return false }
            player.open(url.absoluteString)
            withAnimation(.panel) { screen.panel = nil }
            return true
        } isTargeted: { isTargeted = $0 }
        .onChange(of: style) { player.applyQuality() }
        .onAppear { if player.video == nil { screen.panel = .library } }
    }

    @ViewBuilder private func controls(_ layout: PlayerLayout) -> some View {
        switch layout.form {
        case .tower: TowerControls(showsVolume: layout.showsVolume, air: layout.air)
        case .stage: StageControls(showsVolume: layout.showsVolume)
        case .tile: TileControls()
        case .strip: StripControls(size: layout.controls.size, showsVolume: layout.showsVolume)
        }
    }
}

// MARK: Forms

private struct TowerControls: View {
    let showsVolume: Bool
    let air: Double

    var body: some View {
        VStack(spacing: 0) {
            TitleRow().padding(.top, 26 + air * 0.3)
            Scrubber().padding(.top, 12)
            Transport().padding(.top, 6 + air * 0.2)
            if showsVolume { VolumeRow().padding(.top, 14 + air * 0.2) }
            Spacer(minLength: showsVolume ? 14 : 8)
            UpNextLine()
        }
        .padding(.bottom, 4)
        .frame(maxWidth: 560)
    }
}

private struct StageControls: View {
    let showsVolume: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            TitleRow()
            Scrubber().padding(.top, 12)
            Transport().padding(.top, 8)
            if showsVolume { VolumeRow().padding(.top, 14) }
            Spacer(minLength: 0)
            UpNextLine()
        }
        .padding(.top, 14)
        .padding(.bottom, 4)
        .frame(maxWidth: 520)
    }
}

private struct TileControls: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen

    private var isOpen: Bool { (screen.isHovered || !player.isPlaying) && !player.isAd }

    var body: some View {
        ZStack {
            LinearGradient(stops: [.init(color: .black.opacity(isOpen ? 0.5 : 0), location: 0),
                                   .init(color: .black.opacity(isOpen ? 0.45 : 0), location: 0.5),
                                   .init(color: .black.opacity(0.75), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(player.isAd ? 0 : 1)
                .allowsHitTesting(false)
            if isOpen {
                Transport(scale: 0.9)
                    .shadow(color: .black.opacity(0.4), radius: 8)
                    .transition(.opacity.combined(with: .scale(0.92)))
                VStack {
                    TopBar()
                    Spacer()
                }
                .transition(.opacity)
            }
            if !player.isAd {
                VStack(spacing: 8) {
                    Spacer()
                    TitleRow(isCompact: true)
                    if isOpen { Scrubber(showsTimes: false).transition(.opacity) }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.2), value: isOpen)
    }
}

private struct StripControls: View {
    let size: CGSize
    let showsVolume: Bool
    @Environment(Player.self) private var player

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 5) {
                TitleRow(isCompact: size.width < 420 || size.height < 84)
                if size.height >= 78 { Scrubber(showsTimes: size.height >= 104) }
            }
            .frame(maxWidth: .infinity)
            Transport(scale: min(1, max(0.62, size.height / 130)), spacing: 6, showsPrevious: size.width >= 300, showsNext: size.width >= 210)
            if showsVolume { VolumeRow().frame(width: 130) }
            if size.width >= 380 { MoreMenu() }
        }
    }
}

// MARK: Parts

/// The picture's own colors, or the plain window material without them.
private struct Backdrop: View {
    let artwork: Artwork?

    var body: some View {
        ZStack {
            Rectangle().fill(.windowBackground)
            if let artwork {
                // An overlay, so that the picture's size never reaches the layout.
                Color.clear.overlay {
                    Image(nsImage: artwork.ambient)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .blur(radius: 30, opaque: true)
                        .scaleEffect(1.2)
                }
                .overlay(.black.opacity(artwork.scrim))
                .transition(.opacity)
                .id(ObjectIdentifier(artwork.ambient))
            }
        }
        .animation(.easeInOut(duration: 0.8), value: artwork.map { ObjectIdentifier($0.ambient) })
        .clipped()
        .contentShape(Rectangle())
    }
}

private struct TopBar: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen

    var body: some View {
        HStack(spacing: 4) {
            Spacer()
            if player.sleepTimer != nil {
                Image(systemName: "moon.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .help("Sleep timer is on")
            }
            IconButton("magnifyingglass", "Find a Mix") {
                withAnimation(.panel) { screen.panel = .library }
            }
            MoreMenu()
        }
        // The mirror image of the window buttons: as far from the corner and on the same line.
        .padding(.trailing, 5)
        .frame(height: 40)
    }
}

struct MoreMenu: View {
    var body: some View {
        Menu {
            PlayerMenu()
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(HoverCircle())
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More")
    }
}

/// Behind the "…" button and on the right click anywhere.
struct PlayerMenu: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen
    @Environment(\.openSettings) private var openSettings
    @AppStorage(Preference.style) private var style = CardStyle.video
    @AppStorage(Preference.repeats) private var repeats = false
    @AppStorage(Preference.endless) private var endless = true
    @AppStorage(Preference.floating) private var floating = false

    var body: some View {
        Button("Find a Mix…") { withAnimation(.panel) { screen.panel = .library } }
        if player.hasTracks {
            Button("Tracklist") { withAnimation(.panel) { screen.panel = .tracks } }
        }
        if player.video != nil {
            Button("Up Next") { withAnimation(.panel) { screen.panel = .upNext } }
        }
        Button("Add Link from Clipboard to Queue") {
            if !player.enqueue(link: NSPasteboard.general.string(forType: .string) ?? "") { NSSound.beep() }
        }
        Divider()
        Picker("Card", selection: $style) {
            ForEach(CardStyle.allCases) { Text($0.name).tag($0) }
        }
        SizeMenu(screen: screen)
        Toggle("Keep on Top", isOn: $floating)
        Toggle("Repeat", isOn: $repeats)
        Toggle("Endless Playback", isOn: $endless)
        SleepMenu(player: player)
        if let video = player.video {
            Divider()
            HideMenu(video: video)
            Divider()
            Button("Copy Link at This Moment") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("https://youtu.be/\(video.id)?t=\(Int(player.time))", forType: .string)
            }
            Button("Open on YouTube") {
                player.pause()
                NSWorkspace.shared.open(URL(string: "https://youtu.be/\(video.id)?t=\(Int(player.time))")!)
            }
        }
        Divider()
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
    }
}

struct SizeMenu: View {
    let screen: PlayerScreen
    var hotkeys: Hotkeys?

    var body: some View {
        Menu("Size") {
            Button("Player") { screen.resize?(PlayerLayout.towerSize(style: Preference.card.style, shape: Preference.card.shape)) }
                .keyboardShortcut(hotkeys?[.player]?.menu)
            Button("Tile") { screen.resize?(PlayerLayout.tileSize) }
                .keyboardShortcut(hotkeys?[.tile]?.menu)
            Button("Strip") { screen.resize?(PlayerLayout.stripSize) }
                .keyboardShortcut(hotkeys?[.strip]?.menu)
        }
    }
}

struct SleepMenu: View {
    let player: Player

    var body: some View {
        Menu("Sleep Timer") {
            ForEach([15, 30, 60, 90], id: \.self) { minutes in
                Button("\(minutes) minutes") { player.sleep(after: minutes) }
            }
            if player.hasTracks {
                Button("End of Track") { player.sleepAfterTrack() }
            }
            if player.sleepTimer != nil {
                Divider()
                Button("Turn Off") { player.cancelSleep() }
            }
        }
    }
}

private struct TitleRow: View {
    var isCompact = false
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: isCompact ? 0 : 2) {
                Marquee(text: title)
                    .font(.system(size: isCompact ? 13 : 15, weight: .semibold))
                    .foregroundStyle(.primary)
                Marquee(text: subtitle)
                    .font(.system(size: isCompact ? 11 : 13))
                    .foregroundStyle(isFailed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            if !isCompact, player.video?.title.isEmpty == false {
                HStack(spacing: 6) {
                    IconButton(player.isFavorite ? "star.fill" : "star", player.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                        player.toggleFavorite()
                    }
                    .contentTransition(.symbolEffect(.replace))
                    .background(.primary.opacity(0.08), in: .circle)
                    if player.hasTracks {
                        IconButton("list.bullet", "Tracklist") {
                            withAnimation(.panel) { screen.panel = .tracks }
                        }
                        .background(.primary.opacity(0.08), in: .circle)
                    }
                }
            }
        }
        .frame(height: isCompact ? 32 : 40)
    }

    private var isFailed: Bool { if case .failed = player.status { true } else { false } }

    private var title: String {
        guard let video = player.video else { return String(localized: "Not Playing") }
        if let chapter = player.chapter { return chapter.title }
        return video.title.isEmpty ? String(localized: "Loading…") : video.title
    }

    private var subtitle: String {
        if case .failed(let reason) = player.status { return reason }
        guard let video = player.video else { return String(localized: "Paste a YouTube link or find a mix") }
        if player.isAd { return String(localized: "Ad. The mix starts right after it.") }
        return player.chapter == nil ? video.channel : "\(video.channel) · \(video.title)"
    }
}

private struct Transport: View {
    var scale = 1.0
    var spacing = 34.0
    var showsPrevious = true
    var showsNext = true
    @Environment(Player.self) private var player

    var body: some View {
        HStack(spacing: spacing) {
            if showsPrevious {
                button(player.hasTracks ? "backward.fill" : "gobackward.15",
                       player.hasTracks ? "Previous" : "Back 15 seconds") { player.previous() }
            }
            Button { player.toggle() } label: {
                ZStack {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 36 * scale))
                        .contentTransition(.symbolEffect(.replace.downUp))
                        .opacity(player.isBusy ? 0 : 1)
                    if player.isBusy { ProgressView().controlSize(scale < 0.8 ? .small : .regular) }
                }
                .frame(width: 56 * scale, height: 52 * scale)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            if showsNext {
                button(player.hasTracks ? "forward.fill" : "goforward.30",
                       player.hasTracks ? "Next" : "Forward 30 seconds") { player.next() }
            }
        }
        .foregroundStyle(.primary)
        .disabled(player.video == nil)
        .animation(.easeOut(duration: 0.15), value: player.isBusy)
    }

    private func button(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22 * scale, weight: .medium))
                .frame(width: 46 * scale, height: 46 * scale)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct VolumeRow: View {
    @Environment(Player.self) private var player

    var body: some View {
        @Bindable var player = player
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
            BarSlider(value: $player.volume)
                .accessibilityLabel("Volume")
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
    }
}

private struct EmptyCard: View {
    let cornerRadius: Double

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(.primary.opacity(0.07))
            .overlay {
                Image(systemName: "opticaldisc")
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.ultraLight)
                    .padding(.vertical, 24)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: 120)
            }
    }
}
