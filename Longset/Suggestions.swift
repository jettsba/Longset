import Foundation
import Observation

/// Picks what to play from what YouTube finds similar. The taste is the history on this Mac.
enum Suggestions {
    /// Anything shorter is a clip, not a mix.
    static let shortestMix = 1200.0

    /// The first one goes on when the video ends.
    static func upNext(after video: Video, from related: [Video], history: [Video], now: Date = .now) -> [Video] {
        let others = related.filter { $0.id != video.id }
        let mixes = video.duration >= shortestMix ? others.filter { $0.duration >= shortestMix } : []
        let suited = mixes.isEmpty ? others : mixes
        // Two mixes are often first on each other's lists and would go back and forth all night.
        let played = Dictionary(history.map { ($0.id, $0.playedAt) }, uniquingKeysWith: max)
        let fresh = suited.filter { now.timeIntervalSince(played[$0.id] ?? .distantPast) > 12 * 3600 }
        if !fresh.isEmpty { return fresh }
        return suited.sorted { played[$0.id] ?? .distantPast < played[$1.id] ?? .distantPast }
    }

    /// The mixes to look for similar ones to, by turns the last favorites and the last ones
    /// listened to for a while. Just opened ones only when there are few of those.
    static func seeds(from history: [Video], favorites: [Video] = []) -> [Video] {
        let liked = Array(favorites.prefix(8))
        let known = Set(liked.map(\.id))
        let rest = history.filter { !known.contains($0.id) }
        let heard = Array(rest.filter(\.wasHeard).prefix(12 - liked.count))
        let opened = rest.filter { !$0.wasHeard }.prefix(max(0, 4 - liked.count - heard.count))
        let turns = (0..<max(liked.count, heard.count)).flatMap { index in
            [liked, heard].compactMap { index < $0.count ? $0[index] : nil }
        }
        return turns + opened
    }

    /// One list out of many. Similar to several mixes beats similar to one, recent beats old.
    static func rank(_ lists: [[Video]], excluding history: [Video]) -> [Video] {
        let known = Set(history.map(\.id))
        var scores: [String: Double] = [:]
        var found: [Video] = []
        for (age, list) in lists.enumerated() {
            for (place, video) in list.enumerated() where video.duration >= shortestMix && !known.contains(video.id) {
                if scores[video.id] == nil { found.append(video) }
                scores[video.id, default: 0] += 1 / (1 + 0.15 * Double(age)) / Double(place + 6)
            }
        }
        let order = Dictionary(uniqueKeysWithValues: found.enumerated().map { ($1.id, $0) })
        found.sort { (scores[$0.id]!, order[$1.id]!) > (scores[$1.id]!, order[$0.id]!) }
        // One channel must not take over the list.
        var perChannel: [String: Int] = [:]
        found = found.filter { video in
            perChannel[video.channel, default: 0] += 1
            return perChannel[video.channel]! <= 3
        }
        return Array(found.prefix(40))
    }
}

/// The "For You" list.
@MainActor @Observable
final class ForYou {
    enum Phase { case loading, ready, failed }

    private(set) var phase = Phase.loading
    private(set) var videos: [Video] = []
    @ObservationIgnored private var seeds = Set<String>()

    /// Asks YouTube again only after something else was listened to or liked.
    func refresh(history: [Video], favorites: [Video], hidden: Hidden) async {
        let picked = Suggestions.seeds(from: history.filter { !hidden.covers($0) }, favorites: favorites)
        guard phase != .ready || Set(picked.map(\.id)) != seeds else { return }
        if videos.isEmpty { phase = .loading }
        let lists = await withTaskGroup(of: (Int, [Video]?).self) { group in
            for (index, video) in picked.enumerated() {
                group.addTask { (index, try? await Catalog.related(to: video.id)) }
            }
            var lists = [[Video]?](repeating: nil, count: picked.count)
            for await (index, list) in group { lists[index] = list }
            return lists.compactMap { $0 }
        }
        guard !Task.isCancelled else { return }
        guard !lists.isEmpty else {
            if videos.isEmpty { phase = .failed }
            return
        }
        videos = Suggestions.rank(lists.map { $0.filter { !hidden.covers($0) } }, excluding: history + favorites)
        seeds = Set(picked.map(\.id))
        phase = .ready
    }
}
