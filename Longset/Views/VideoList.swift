import SwiftUI

struct VideoRow: View {
    /// The list the row is on.
    enum Place { case history, favorites, queue, found }

    let video: Video
    var place = Place.found
    let action: () -> Void
    @Environment(Player.self) private var player
    @State private var isHovered = false

    private var isCurrent: Bool { video.id == player.video?.id }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                AsyncImage(url: video.smallThumbnail) { $0.resizable().scaledToFill() } placeholder: { Color.primary.opacity(0.08) }
                    .frame(width: 80, height: 45)
                    .overlay(alignment: .bottom) {
                        if place == .history || place == .favorites, video.resumePoint > 0 {
                            Bar(value: video.position / video.duration, isActive: false)
                                .frame(height: 3)
                                .padding(4)
                                .environment(\.colorScheme, .dark)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(video.title)
                        .font(.system(size: 12, weight: isCurrent ? .semibold : .medium))
                        .lineLimit(2)
                    HStack(spacing: 4) {
                        if isCurrent { Image(systemName: "speaker.wave.2.fill").font(.system(size: 9)) }
                        if place != .queue, player.isQueued(video) {
                            Image(systemName: "text.badge.checkmark").font(.system(size: 9)).accessibilityLabel("In the queue")
                        }
                        Text(video.channel).lineLimit(1)
                        // A long channel name gives way to the numbers.
                        numbers.fixedSize()
                        if isHovered { Spacer(minLength: 20) }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(.primary.opacity(isHovered ? 0.09 : 0), in: .rect(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottomTrailing) {
            Menu { menu } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Circle())
            }
            .menuStyle(.button)
            .buttonStyle(HoverCircle())
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(4)
            .opacity(isHovered ? 1 : 0)
            .accessibilityLabel("More")
        }
        .onHover { isHovered = $0 }
        .draggable(video.url)
        .contextMenu { menu }
    }

    @ViewBuilder private var menu: some View {
        if player.isQueued(video) {
            Button("Remove from Queue") { player.dequeue(video) }
        } else if !isCurrent {
            Button("Add to Queue") { player.enqueue([video]) }
        }
        Button(player.favorites.contains(video) ? "Remove from Favorites" : "Add to Favorites") { player.favorites.toggle(video) }
        if place == .history {
            Button("Remove from History") { player.library.remove(video) }
        }
        if place == .found {
            Divider()
            HideMenu(video: video)
        }
        Divider()
        Button("Copy Link") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(video.url.absoluteString, forType: .string)
        }
    }

    private var numbers: some View {
        HStack(spacing: 4) {
            if video.duration > 0 {
                Text(verbatim: "·")
                Text(video.duration.clock)
            }
            if place == .found, let views = video.views {
                Text(verbatim: "·")
                HStack(spacing: 2) {
                    Image(systemName: "play").font(.system(size: 8, weight: .semibold))
                    Text(views, format: .number.notation(.compactName))
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(views) views")
            }
        }
    }
}

/// Keeps a video or everything from its channel out of the suggestions. A check mark means it is out.
struct HideMenu: View {
    let video: Video
    @Environment(Player.self) private var player

    var body: some View {
        Menu("Don't Suggest") {
            Toggle("This Video", isOn: Binding { player.hidden.contains(video) } set: { _ in player.toggleHidden(video) })
            if !video.channel.isEmpty {
                Toggle("Channel \(Hidden.name(video.channel))", isOn: Binding { player.hidden.contains(channel: video.channel) }
                    set: { _ in player.toggleHidden(channel: video.channel) })
            }
        }
    }
}

/// What a panel has on top: the title, a way back and maybe a button of its own.
struct PanelBar<Accessory: View>: View {
    let title: LocalizedStringKey
    var canClose = true
    @ViewBuilder var accessory: Accessory
    @Environment(PlayerScreen.self) private var screen

    var body: some View {
        ZStack {
            Text(title).font(.system(size: 13, weight: .semibold))
            HStack(spacing: 4) {
                Spacer()
                accessory
                if canClose {
                    IconButton("chevron.down", "Back to Player") {
                        withAnimation(.panel) { screen.panel = nil }
                    }
                }
            }
        }
        // In line with the window buttons and with the bar of the player.
        .padding(.horizontal, 5)
        .frame(height: 40)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        .padding(.bottom, 6)
    }
}

extension PanelBar where Accessory == EmptyView {
    init(title: LocalizedStringKey, canClose: Bool = true) {
        self.init(title: title, canClose: canClose) {}
    }
}

/// A small text button that stays pressed while it is on.
struct Chip: View {
    let title: LocalizedStringKey
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .foregroundStyle(isOn ? Color(nsColor: .windowBackgroundColor) : Color.primary.opacity(0.6))
                .background(Color.primary.opacity(isOn ? 0.85 : 0.1), in: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
