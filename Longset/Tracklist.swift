import Foundation

/// Finds the tracklist in a video description.
enum Tracklist {
    static func parse(_ description: String, duration: Double) -> [Chapter] {
        var chapters: [Chapter] = []
        for line in description.components(separatedBy: .newlines) {
            guard let chapter = chapter(in: line) else { continue }
            if duration > 0, chapter.start >= duration { continue }
            // Times only ever go up. A line that goes back belongs to something else.
            if let last = chapters.last, chapter.start <= last.start { continue }
            chapters.append(chapter)
        }
        return chapters.count >= 3 ? chapters : []
    }

    private static func chapter(in line: String) -> Chapter? {
        let time = /(?:(\d{1,2}):)?(\d{1,3}):(\d{2})(?!\d)/
        guard let match = line.firstMatch(of: time) else { return nil }
        let start = (match.1.flatMap { Double($0) } ?? 0) * 3600
            + (Double(match.2) ?? 0) * 60 + (Double(match.3) ?? 0)

        // Whatever is left of the line without its times is the title.
        let edges = CharacterSet(charactersIn: " \t-–—:|•·.,~>[](){}")
        var title = line.replacing(time, with: " ")
            .replacing(/\s+/, with: " ")
            .trimmingCharacters(in: edges)
        title = title.replacing(/^#?\d{1,3}[.)]\s+/, with: "").trimmingCharacters(in: edges.subtracting(.init(charactersIn: ")]")))
        // Trimming eats the closing bracket of "(Extended Mix)".
        for (open, close) in [("(", ")"), ("[", "]")] where title.contains(open) && !title.contains(close) {
            title += close
        }
        guard !title.isEmpty, title.count < 160, !title.contains("://") else { return nil }
        return Chapter(title: title, start: start)
    }
}
