import Foundation

/// YouTube's own search page, read without an API key.
enum Search {
    enum Failure: Error { case unreadable }

    static func videos(matching query: String, longOnly: Bool) async throws -> [Video] {
        var parts = URLComponents(string: "https://www.youtube.com/results")!
        parts.queryItems = [URLQueryItem(name: "search_query", value: query)]
        if longOnly {
            // The "Over 20 minutes" filter.
            parts.queryItems?.append(URLQueryItem(name: "sp", value: "EgIYAg=="))
        }
        var request = URLRequest(url: parts.url!)
        request.setValue(YouTubePage.userAgent, forHTTPHeaderField: "User-Agent")
        // "Reject all" for the European cookie page, which otherwise replaces the results.
        request.setValue("SOCS=CAI", forHTTPHeaderField: "Cookie")
        request.httpShouldHandleCookies = false

        let (data, _) = try await URLSession.shared.data(for: request)
        return try parse(data)
    }

    private static func parse(_ data: Data) throws -> [Video] {
        guard let start = data.range(of: Data("var ytInitialData = ".utf8)),
              let end = data.range(of: Data(";</script>".utf8), in: start.upperBound..<data.endIndex),
              let json = try? JSONSerialization.jsonObject(with: data[start.upperBound..<end.lowerBound])
        else { throw Failure.unreadable }

        var found: [Video] = []
        collect(json, into: &found)
        var seen = Set<String>()
        return found.filter { seen.insert($0.id).inserted }
    }

    private static func collect(_ node: Any, into found: inout [Video]) {
        if let list = node as? [Any] {
            for item in list { collect(item, into: &found) }
        } else if let object = node as? [String: Any] {
            if let renderer = object["videoRenderer"] as? [String: Any] {
                if let video = video(renderer) { found.append(video) }
                return
            }
            for (key, value) in object where key != "topbar" { collect(value, into: &found) }
        }
    }

    private static func video(_ renderer: [String: Any]) -> Video? {
        guard let id = renderer["videoId"] as? String, let title = text(renderer["title"]) else { return nil }
        // No length means a live stream or a premiere, neither has a timeline to show.
        guard let length = text(renderer["lengthText"]) else { return nil }
        let duration = length.split(separator: ":").reduce(0.0) { $0 * 60 + (Double($1) ?? 0) }
        return Video(id: id, title: title, channel: text(renderer["ownerText"]) ?? "", duration: duration)
    }

    private static func text(_ node: Any?) -> String? {
        guard let node = node as? [String: Any] else { return nil }
        if let simple = node["simpleText"] as? String { return simple }
        let runs = node["runs"] as? [[String: Any]]
        return runs?.compactMap { $0["text"] as? String }.joined()
    }
}
