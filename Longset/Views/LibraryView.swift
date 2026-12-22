import SwiftUI

/// Search and everything played before.
struct LibraryView: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen
    @AppStorage(Preference.longOnly) private var longOnly = true
    @State private var query = ""
    @State private var results: [Video] = []
    @State private var phase = Phase.recent
    @FocusState private var isFocused: Bool

    private enum Phase { case recent, searching, results, failed }
    private let ideas = ["deep house vinyl", "lock in playlist", "minimal techno set", "ambient mix", "liquid dnb", "jazz kissa"]

    var body: some View {
        VStack(spacing: 0) {
            PanelBar(title: "Library", canClose: player.video != nil)
            field
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task { isFocused = true }
        .task(id: "\(query)|\(longOnly)") { await search() }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search or paste a link", text: $query)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit { if let first = results.first, phase == .results { choose(first) } }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Clear")
                Button { longOnly.toggle() } label: {
                    Text("20+ min")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .foregroundStyle(longOnly ? Color(nsColor: .windowBackgroundColor) : Color.primary.opacity(0.6))
                        .background(Color.primary.opacity(longOnly ? 0.85 : 0.1), in: .capsule)
                }
                .buttonStyle(.plain)
                .help("Only videos longer than 20 minutes")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 11)
        .frame(height: 34)
        .background(.primary.opacity(0.09), in: .capsule)
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .recent where player.library.videos.isEmpty: welcome
        case .recent: list(player.library.videos, isHistory: true)
        case .searching where results.isEmpty: ProgressView().frame(maxHeight: .infinity)
        case .searching, .results:
            if results.isEmpty {
                ContentUnavailableView.search(text: query).frame(maxHeight: .infinity)
            } else {
                list(results, isHistory: false)
            }
        case .failed:
            ContentUnavailableView {
                Label("Search Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Check your internet connection. Links still work.")
            } actions: {
                Button("Try Again") { Task { await search() } }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            Image(systemName: "opticaldisc")
                .font(.system(size: 52, weight: .ultraLight))
                .foregroundStyle(.secondary)
            Text("Paste a YouTube link, drop it on the window or start with one of these")
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(width: 240)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(ideas, id: \.self) { idea in
                    Button { query = idea } label: {
                        Text(idea)
                            .font(.system(size: 12, weight: .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(.primary.opacity(0.08), in: .capsule)
                    }
                    .buttonStyle(PressStyle())
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(maxHeight: .infinity)
    }

    private func list(_ videos: [Video], isHistory: Bool) -> some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(videos) { video in
                    VideoRow(video: video, isCurrent: video.id == player.video?.id, isHistory: isHistory) { choose(video) }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
        }
    }

    private func choose(_ video: Video) {
        // Picking what is already on just brings the player back.
        if video.id == player.video?.id { player.play() } else { player.start(video) }
        withAnimation(.panel) { screen.panel = nil }
    }

    private func search() async {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else {
            phase = .recent
            results = []
            return
        }
        if player.open(query) {
            withAnimation(.panel) { screen.panel = nil }
            return
        }
        phase = .searching
        try? await Task.sleep(for: .seconds(0.4))
        guard !Task.isCancelled else { return }
        do {
            let found = try await Search.videos(matching: query, longOnly: longOnly)
            guard !Task.isCancelled else { return }
            results = found
            phase = .results
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            phase = .failed
        }
    }
}

private struct VideoRow: View {
    let video: Video
    let isCurrent: Bool
    let isHistory: Bool
    let action: () -> Void
    @Environment(Player.self) private var player
    @State private var isHovered = false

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
                        Text(video.duration > 0 ? "\(video.channel) · \(video.duration.clock)" : video.channel)
                            .lineLimit(1)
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
}

/// The tracklist of the mix that is on.
struct TracksView: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen

    var body: some View {
        VStack(spacing: 0) {
            PanelBar(title: "Tracklist", canClose: true)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(Array(player.chapters.enumerated()), id: \.offset) { index, chapter in
                            TrackRow(chapter: chapter, isCurrent: index == player.chapterIndex, isPlaying: player.isPlaying) {
                                player.seek(to: chapter.start)
                                if !player.isPlaying { player.play() }
                            }
                            .id(index)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
                .onAppear { proxy.scrollTo(player.chapterIndex, anchor: .center) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct TrackRow: View {
    let chapter: Chapter
    let isCurrent: Bool
    let isPlaying: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Group {
                    if isCurrent {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                    } else {
                        Text(chapter.start.clock).monospacedDigit()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(isCurrent ? .primary : .secondary)
                .frame(width: 50, alignment: .trailing)
                Text(chapter.title)
                    .font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(.primary.opacity(isCurrent ? 0.12 : isHovered ? 0.07 : 0), in: .rect(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct PanelBar: View {
    let title: LocalizedStringKey
    let canClose: Bool
    @Environment(PlayerScreen.self) private var screen

    var body: some View {
        ZStack {
            Text(title).font(.system(size: 13, weight: .semibold))
            HStack {
                Spacer()
                if canClose {
                    IconButton("chevron.down", "Back to Player") {
                        withAnimation(.panel) { screen.panel = nil }
                    }
                }
            }
        }
        .frame(height: 48)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }
}
