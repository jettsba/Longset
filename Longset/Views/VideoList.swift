import SwiftUI

struct VideoRow: View {
    let video: Video
    var isHistory = false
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
                        if isHistory, video.resumePoint > 0 {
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
                        Text(video.channel).lineLimit(1)
                        // A long channel name gives way to the numbers.
                        numbers.fixedSize()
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
        .onHover { isHovered = $0 }
        .draggable(video.url)
        .contextMenu {
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(video.url.absoluteString, forType: .string)
            }
            if isHistory {
                Button("Remove from Library", role: .destructive) { player.library.remove(video) }
            }
        }
    }

    private var numbers: some View {
        HStack(spacing: 4) {
            if video.duration > 0 {
                Text(verbatim: "·")
                Text(video.duration.clock)
            }
            if !isHistory, let views = video.views {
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
