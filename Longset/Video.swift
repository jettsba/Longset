import Foundation

struct Video: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var channel: String
    var duration: Double = 0
    var chapters: [Chapter] = []
    var position: Double = 0
    var playedAt: Date = .distantPast
    // Optional, because libraries saved by older versions lack them.
    var views: Int?
    var finished: Bool?

    var url: URL { URL(string: "https://www.youtube.com/watch?v=\(id)")! }
    var smallThumbnail: URL { URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")! }

    /// Best first. The large one does not exist for every video.
    var thumbnails: [URL] {
        ["maxresdefault", "sddefault", "hqdefault"].map {
            URL(string: "https://i.ytimg.com/vi/\(id)/\($0).jpg")!
        }
    }

    /// Where to pick up from. Short videos, first seconds and the very end start over.
    var resumePoint: Double {
        guard duration > 600, position > 30, position < duration - 60 else { return 0 }
        return position
    }

    var wasHeard: Bool { finished == true || position >= 300 }
}

struct Chapter: Codable, Hashable {
    var title: String
    var start: Double
}

struct VideoLink: Equatable {
    var id: String
    var time: Double?

    /// Accepts watch, youtu.be, shorts, live and embed links, with or without a scheme.
    init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace),
              let parts = URLComponents(string: text.contains("://") ? text : "https://" + text),
              let host = parts.host?.lowercased() else { return nil }
        let path = parts.path.split(separator: "/").map(String.init)
        let query = { (name: String) in parts.queryItems?.first { $0.name == name }?.value }

        var candidate: String?
        if parts.scheme == "longset" {
            candidate = parts.host
        } else if host == "youtu.be" {
            candidate = path.first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            if path.first == "watch" {
                candidate = query("v")
            } else if path.count > 1, ["shorts", "live", "embed", "v"].contains(path[0]) {
                candidate = path[1]
            }
        }
        guard let candidate, candidate.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil else { return nil }
        id = candidate
        time = (query("t") ?? query("start")).flatMap(Self.seconds)
    }

    /// "90", "90s" and "1h2m3s".
    private static func seconds(_ text: String) -> Double? {
        if let plain = Double(text) { return plain }
        guard let match = text.wholeMatch(of: /(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?/) else { return nil }
        let value = { (part: Substring?) in part.flatMap { Double($0) } ?? 0 }
        return value(match.1) * 3600 + value(match.2) * 60 + value(match.3)
    }
}

/// A playlist, on its own or around a video.
struct PlaylistLink: Equatable {
    var id: String

    init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.contains(where: \.isWhitespace),
              let parts = URLComponents(string: text.contains("://") ? text : "https://" + text),
              let host = parts.host?.lowercased(),
              parts.scheme == "longset" || host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com"),
              let list = parts.queryItems?.first(where: { $0.name == "list" })?.value,
              list.wholeMatch(of: /[A-Za-z0-9_-]{2,}/) != nil,
              // Endless radios YouTube makes up around a video. Similar videos do the same here.
              !list.hasPrefix("RD") else { return nil }
        id = list
    }
}
