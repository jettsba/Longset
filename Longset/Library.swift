import Foundation
import Observation

/// Lists kept on this Mac, one JSON file each.
struct Shelf {
    private let file: URL

    init(_ name: String) {
        let folder = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "Longset")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appending(path: name + ".json")
    }

    func read<Value: Decodable>() -> Value? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    func write(_ value: some Encodable) {
        try? JSONEncoder().encode(value).write(to: file, options: .atomic)
    }
}

/// Everything played so far, newest first, with the place each video was left at.
@MainActor @Observable
final class Library {
    private(set) var videos: [Video] = []
    @ObservationIgnored private let shelf = Shelf("library")
    @ObservationIgnored private let limit = 200

    init() { videos = shelf.read() ?? [] }

    subscript(id: String) -> Video? { videos.first { $0.id == id } }

    /// Moves the video to the top.
    func add(_ video: Video) {
        var video = video
        video.playedAt = .now
        videos.removeAll { $0.id == video.id }
        videos.insert(video, at: 0)
        if videos.count > limit { videos.removeLast(videos.count - limit) }
        save()
    }

    func update(_ video: Video) {
        guard let index = videos.firstIndex(where: { $0.id == video.id }) else { return }
        // When it was played is known here, not by whoever sends the update.
        let playedAt = videos[index].playedAt
        videos[index] = video
        videos[index].playedAt = playedAt
        save()
    }

    func remove(_ video: Video) {
        videos.removeAll { $0.id == video.id }
        save()
    }

    private func save() { shelf.write(videos) }
}

/// Liked videos, the last one first.
@MainActor @Observable
final class Favorites {
    private(set) var videos: [Video] = []
    @ObservationIgnored private let shelf = Shelf("favorites")

    init() { videos = shelf.read() ?? [] }

    func contains(_ video: Video) -> Bool { videos.contains { $0.id == video.id } }

    func toggle(_ video: Video) {
        if contains(video) {
            videos.removeAll { $0.id == video.id }
        } else {
            videos.insert(video, at: 0)
        }
        shelf.write(videos)
    }
}

/// What must not be suggested again.
@MainActor @Observable
final class Hidden {
    private struct Content: Codable {
        var videos: [Video] = []
        var channels: [String] = []
    }

    private var content = Content()
    @ObservationIgnored private let shelf = Shelf("hidden")

    init() { content = shelf.read() ?? Content() }

    var videos: [Video] { content.videos }
    var channels: [String] { content.channels }
    var isEmpty: Bool { videos.isEmpty && channels.isEmpty }

    func contains(_ video: Video) -> Bool { videos.contains { $0.id == video.id } }
    func contains(channel: String) -> Bool { channels.contains(Self.name(channel)) }
    /// Either way.
    func covers(_ video: Video) -> Bool { contains(video) || contains(channel: video.channel) }

    func toggle(_ video: Video) {
        if contains(video) { content.videos.removeAll { $0.id == video.id } } else { content.videos.insert(video, at: 0) }
        shelf.write(content)
    }

    func toggle(channel: String) {
        let channel = Self.name(channel)
        if contains(channel: channel) { content.channels.removeAll { $0 == channel } } else { content.channels.insert(channel, at: 0) }
        shelf.write(content)
    }

    /// YouTube calls the channels it makes for artists "Name - Topic" in some places and "Name" in others.
    static func name(_ channel: String) -> String {
        channel.hasSuffix(" - Topic") ? String(channel.dropLast(8)) : channel
    }
}
