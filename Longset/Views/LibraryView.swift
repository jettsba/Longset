import SwiftUI

/// Search and everything played before.
struct LibraryView: View {
    @Environment(Player.self) private var player
    @Environment(PlayerScreen.self) private var screen
    @AppStorage(Preference.longOnly) private var longOnly = true
    @State private var query = ""
    @State private var results: [Video] = []
    @State private var phase = Phase.recent
    /// The history comes first every time.
    @State private var tab = Tab.history
    /// More results where these came from.
    @State private var next: String?
    @State private var isLoadingMore = false
    @FocusState private var isFocused: Bool

    private enum Tab { case history, favorites, forYou }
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
                Chip(title: "20+ min", isOn: longOnly) { longOnly.toggle() }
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
        case .recent where player.library.videos.isEmpty && player.favorites.videos.isEmpty: welcome
        case .recent: tabs
        case .searching where results.isEmpty: ProgressView().frame(maxHeight: .infinity)
        case .searching, .results:
            if results.isEmpty {
                ContentUnavailableView.search(text: query).frame(maxHeight: .infinity)
            } else {
                list(results, .found)
            }
        case .failed:
            offline { Task { await search() } }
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

    private var tabs: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Chip(title: "History", isOn: tab == .history) { tab = .history }
                Chip(title: "Favorites", isOn: tab == .favorites) { tab = .favorites }
                Chip(title: "For You", isOn: tab == .forYou) { tab = .forYou }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            switch tab {
            case .history: list(player.library.videos, .history)
            case .favorites: favorites
            case .forYou: forYou.task { await refreshForYou() }
            }
        }
    }

    @ViewBuilder private var favorites: some View {
        if player.favorites.videos.isEmpty {
            ContentUnavailableView("No Favorites", systemImage: "star", description: Text("Click the star in the player to keep a mix here."))
                .frame(maxHeight: .infinity)
        } else {
            // The history knows where each was left.
            list(player.favorites.videos.map { player.library[$0.id] ?? $0 }, .favorites)
        }
    }

    private func refreshForYou() async {
        await player.forYou.refresh(history: player.library.videos, favorites: player.favorites.videos, hidden: player.hidden)
    }

    /// Picked by what the history and the favorites have, on this Mac.
    @ViewBuilder private var forYou: some View {
        switch player.forYou.phase {
        case .loading: ProgressView().frame(maxHeight: .infinity)
        case .ready where player.forYou.videos.isEmpty:
            ContentUnavailableView("Nothing Yet", systemImage: "opticaldisc", description: Text("Listen to a few mixes, similar ones will appear here."))
                .frame(maxHeight: .infinity)
        case .ready: list(player.forYou.videos.filter { !player.hidden.covers($0) }, .found)
        case .failed:
            offline { Task { await refreshForYou() } }
        }
    }

    private func offline(retry: @escaping () -> Void) -> some View {
        ContentUnavailableView {
            Label("Search Unavailable", systemImage: "wifi.exclamationmark")
        } description: {
            Text("Check your internet connection. Links still work.")
        } actions: {
            Button("Try Again", action: retry)
        }
        .frame(maxHeight: .infinity)
    }

    private func list(_ videos: [Video], _ place: VideoRow.Place) -> some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(videos) { video in
                    VideoRow(video: video, place: place) { choose(video) }
                }
                if phase == .results, next != nil { moreButton }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
        }
    }

    private var moreButton: some View {
        Button { Task { await loadMore() } } label: {
            ZStack {
                Text("Show More")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .opacity(isLoadingMore ? 0 : 1)
                if isLoadingMore { ProgressView().controlSize(.small) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(isLoadingMore)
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
            let page = try await Catalog.search(query, longOnly: longOnly)
            guard !Task.isCancelled else { return }
            results = page.videos
            next = page.next
            phase = .results
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            phase = .failed
        }
    }

    private func loadMore() async {
        guard let token = next, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        // Without a connection the button simply stays.
        guard let page = try? await Catalog.more(token), next == token else { return }
        let known = Set(results.map(\.id))
        results += page.videos.filter { !known.contains($0.id) }
        next = page.next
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
