import Foundation
import Observation

/// Everything played so far, newest first, with the place each video was left at.
@MainActor @Observable
final class Library {
    private(set) var videos: [Video] = []
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let limit = 200

    init() {
        let folder = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "Longset")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appending(path: "library.json")
        if let data = try? Data(contentsOf: file) {
            videos = (try? JSONDecoder().decode([Video].self, from: data)) ?? []
        }
    }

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

    func clear() {
        videos = []
        save()
    }

    private func save() {
        try? JSONEncoder().encode(videos).write(to: file, options: .atomic)
    }
}
