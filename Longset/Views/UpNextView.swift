import SwiftUI

/// The line at the bottom of the player: what goes on next, and the way to the whole list.
struct UpNextLine: View {
    static let height = 30.0

    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen
    @AppStorage(Preference.endless) private var endless = true
    @AppStorage(Preference.repeats) private var repeats = false
    @State private var isHovered = false

    var body: some View {
        Button { withAnimation(.panel) { screen.panel = .upNext } } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold))
                label.lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(isHovered ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .opacity(player.video == nil ? 0 : 1)
        .disabled(player.video == nil)
    }

    private var label: Text {
        if !repeats, let next = player.queue.first ?? (endless ? player.upNext?.first : nil) {
            Text("Up Next: \(next.title)")
        } else {
            Text("Similar")
        }
    }
}

/// The queue, and under it videos similar to the one that is on. When the queue is over,
/// in endless playback the first similar one follows, and then has a list of its own.
struct UpNextView: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen
    @AppStorage(Preference.endless) private var endless = true
    @AppStorage(Preference.repeats) private var repeats = false

    var body: some View {
        VStack(spacing: 0) {
            PanelBar(title: "Up Next") {
                Button { endless.toggle() } label: {
                    Image(systemName: "infinity")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(endless ? .primary : .tertiary)
                        .frame(width: 34, height: 24)
                        .background(.primary.opacity(endless ? 0.16 : 0), in: .capsule)
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .help("Endless Playback")
                .accessibilityLabel("Endless Playback")
                .accessibilityAddTraits(endless ? .isSelected : [])
            }
            if !player.queue.isEmpty {
                // Nothing twice: the rows are told apart by the video.
                list((player.upNext ?? []).filter { !player.isQueued($0) })
            } else if let videos = player.upNext {
                if videos.isEmpty {
                    ContentUnavailableView("Nothing Similar", systemImage: "opticaldisc").frame(maxHeight: .infinity)
                } else {
                    list(videos)
                }
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { screen.isListAtTop = true }
    }

    private func list(_ videos: [Video]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if !player.queue.isEmpty {
                    HStack {
                        header("Queue")
                        Spacer()
                        Button("Clear") { player.clearQueue() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 6)
                    }
                    ForEach(player.queue) { row($0, .queue) }
                    if !videos.isEmpty { header("Similar") }
                    ForEach(videos) { row($0) }
                } else if endless, !repeats {
                    header("Plays Next")
                    row(videos[0])
                    if videos.count > 1 { header("Similar") }
                    ForEach(videos.dropFirst()) { row($0) }
                } else {
                    header("Similar")
                    ForEach(videos) { row($0) }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
        }
        // Another video, another list.
        .id(player.video?.id)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top <= 1 } action: { screen.isListAtTop = $1 }
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }

    private func row(_ video: Video, _ place: VideoRow.Place = .found) -> some View {
        VideoRow(video: video, place: place) {
            player.start(video)
            withAnimation(.panel) { screen.panel = nil }
        }
    }
}
