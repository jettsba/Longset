import Foundation

/// Search, similar videos and playlists, read with the requests YouTube's own page makes. No API key.
enum Catalog {
    enum Failure: Error { case unreadable }

    struct Page {
        var videos: [Video]
        /// Asks for the page after this one.
        var next: String?
    }

    static func search(_ query: String, longOnly: Bool) async throws -> Page {
        // The "Over 20 minutes" filter.
        try await load("search", longOnly ? ["query": query, "params": "EgIYAg=="] : ["query": query])
    }

    static func more(_ next: String) async throws -> Page {
        try await load("search", ["continuation": next])
    }

    /// What YouTube lists next to the video, best first.
    static func related(to id: String) async throws -> [Video] {
        try await load("next", ["videoId": id]).videos.filter { $0.id != id }
    }

    /// The whole playlist, as far as it makes sense to queue. Private ones come back unreadable.
    static func playlist(_ id: String) async throws -> [Video] {
        var page = try await load("browse", ["browseId": "VL" + id])
        var videos = page.videos
        while let next = page.next, videos.count < 500 {
            guard let more = try? await load("browse", ["continuation": next]), !more.videos.isEmpty else { break }
            page = more
            videos += more.videos
        }
        guard !videos.isEmpty else { throw Failure.unreadable }
        var seen = Set<String>()
        return videos.filter { seen.insert($0.id).inserted }
    }

    /// Name and channel of a video known only by its link.
    static func about(_ id: String) async throws -> Video {
        struct About: Decodable { var title: String, author_name: String }
        let url = URL(string: "https://www.youtube.com/oembed?format=json&url=https://youtu.be/\(id)")!
        let about = try JSONDecoder().decode(About.self, from: await URLSession.shared.data(from: url).0)
        return Video(id: id, title: about.title, channel: about.author_name)
    }

    private static func load(_ endpoint: String, _ query: [String: String]) async throws -> Page {
        // In English whatever the country, so that "1.4M views" can be read.
        let client = ["clientName": "WEB", "clientVersion": "2.20261221.00.00", "hl": "en"]
        var body: [String: Any] = query
        body["context"] = ["client": client]

        var request = URLRequest(url: URL(string: "https://www.youtube.com/youtubei/v1/\(endpoint)?prettyPrint=false")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(YouTubePage.userAgent, forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) else { throw Failure.unreadable }
        return parse(json)
    }

    // MARK: Parsing

    static func parse(_ json: Any) -> Page {
        var page = Page(videos: [])
        collect(json, into: &page)
        var seen = Set<String>()
        page.videos = page.videos.filter { seen.insert($0.id).inserted }
        return page
    }

    private static func collect(_ node: Any, into page: inout Page) {
        if let list = node as? [Any] {
            for item in list { collect(item, into: &page) }
        } else if let object = node as? [String: Any] {
            if let item = object["videoRenderer"] as? [String: Any] {
                if let video = found(item) { page.videos.append(video) }
            } else if let item = object["lockupViewModel"] as? [String: Any] {
                if let video = listed(item) { page.videos.append(video) }
            } else if let item = object["playlistVideoRenderer"] as? [String: Any] {
                if let video = queued(item) { page.videos.append(video) }
            } else if let item = object["continuationItemRenderer"] {
                // A playlist has one more after its own, for the empty rest of the page.
                page.next = page.next ?? first("token", in: item) as? String
            } else {
                for (key, value) in object where key != "topbar" { collect(value, into: &page) }
            }
        }
    }

    /// A search result.
    private static func found(_ item: [String: Any]) -> Video? {
        // No length means a live stream or a premiere, neither has a timeline to show.
        guard let id = item["videoId"] as? String, let title = text(item["title"]),
              let duration = text(item["lengthText"]).flatMap(seconds) else { return nil }
        return Video(id: id, title: title, channel: text(item["ownerText"]) ?? "", duration: duration,
                     views: text(item["shortViewCountText"]).flatMap(count))
    }

    /// A similar video.
    private static func listed(_ item: [String: Any]) -> Video? {
        guard item["contentType"] as? String == "LOCKUP_CONTENT_TYPE_VIDEO", let id = item["contentId"] as? String,
              let about = first("lockupMetadataViewModel", in: item) as? [String: Any],
              let title = (about["title"] as? [String: Any])?["content"] as? String,
              let duration = all("text", in: item["contentImage"] ?? "").lazy.compactMap({ ($0 as? String).flatMap(seconds) }).first
        else { return nil }
        let lines = all("text", in: about["metadata"] ?? "").compactMap { ($0 as? [String: Any])?["content"] as? String }
        return Video(id: id, title: title, channel: lines.first ?? "", duration: duration,
                     views: lines.dropFirst().lazy.compactMap(count).first)
    }

    /// A line of a playlist. Deleted and private videos stay on it, but cannot be played.
    private static func queued(_ item: [String: Any]) -> Video? {
        guard let id = item["videoId"] as? String, let title = text(item["title"]), item["isPlayable"] as? Bool != false,
              let duration = (item["lengthSeconds"] as? String).flatMap(Double.init) else { return nil }
        return Video(id: id, title: title, channel: text(item["shortBylineText"]) ?? "", duration: duration)
    }

    private static func text(_ node: Any?) -> String? {
        guard let node = node as? [String: Any] else { return nil }
        if let simple = node["simpleText"] as? String { return simple }
        let runs = node["runs"] as? [[String: Any]]
        return runs?.compactMap { $0["text"] as? String }.joined()
    }

    private static func first(_ name: String, in node: Any) -> Any? { all(name, in: node).first }

    /// Every value under the name, as deep as it goes.
    private static func all(_ name: String, in node: Any) -> [Any] {
        if let list = node as? [Any] { return list.flatMap { all(name, in: $0) } }
        guard let object = node as? [String: Any] else { return [] }
        if let value = object[name] { return [value] }
        return object.values.flatMap { all(name, in: $0) }
    }

    /// "1:05:21"
    static func seconds(_ text: String) -> Double? {
        let parts = text.split(separator: ":").map { Double($0) }
        guard parts.count > 1, !parts.contains(nil) else { return nil }
        return parts.reduce(0) { $0 * 60 + $1! }
    }

    /// "1.4M views", "1,234 views" and "91".
    static func count(_ text: String) -> Int? {
        guard let match = text.wholeMatch(of: /([\d.,]+)\s?([KMB]?)(?: views?)?/),
              let number = Double(match.1.replacing(",", with: "")) else { return nil }
        let scales: [String: Double] = ["K": 1e3, "M": 1e6, "B": 1e9]
        return Int((number * (scales[String(match.2)] ?? 1)).rounded())
    }
}
