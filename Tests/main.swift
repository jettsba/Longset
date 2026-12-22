// Run with Tests/run.sh
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ expected: T, line: Int = #line) {
    if got == expected { return }
    failures += 1
    print("line \(line): got \(got), expected \(expected)")
}
func tracks(_ text: String, _ duration: Double = 10_000) -> [String] {
    Tracklist.parse(text, duration: duration).map { "\(Int($0.start)) \($0.title)" }
}

// Times in front, with an hour, numbers and stray punctuation.
check(tracks("Tracklist:\n00:00 Intro\n1. 04:35 - Larry Heard — Can You Feel It\n[1:02:10] Moodymann (Dub Mix)"),
      ["0 Intro", "275 Larry Heard — Can You Feel It", "3730 Moodymann (Dub Mix)"])
// Times at the end and in brackets.
check(tracks("Kerri Chandler - Rain (0:00)\nTheo Parrish - Solitary Flight (7:15)\nSt Germain - Rose Rouge [13:40]"),
      ["0 Kerri Chandler - Rain", "435 Theo Parrish - Solitary Flight", "820 St Germain - Rose Rouge"])
// Ranges.
check(tracks("0:00 - 3:10 One\n3:10 - 6:00 Two\n6:00 - 9:00 Three"), ["0 One", "190 Two", "360 Three"])
// A number in the title stays.
check(tracks("0:00 808 State - Pacific\n5:00 4hero - Mr Kirk\n9:00 7th Plain"),
      ["0 808 State - Pacific", "300 4hero - Mr Kirk", "540 7th Plain"])
// Not a tracklist: too few, out of order, past the end.
check(tracks("Live every Friday 20:00\nDoors 19:30"), [])
check(tracks("0:00 A\n5:00 B\n2:00 C\n9:00 D\n59:00 E", 600), ["0 A", "300 B", "540 D"])
check(tracks(""), [])

check(VideoLink("https://www.youtube.com/watch?v=yfzDBgEpTQU&t=1h2m3s")?.time, 3723)
check(VideoLink("https://youtu.be/yfzDBgEpTQU?si=abc&t=90")?.time, 90)
for link in ["youtu.be/yfzDBgEpTQU", "music.youtube.com/watch?v=yfzDBgEpTQU", "https://m.youtube.com/watch?app=desktop&v=yfzDBgEpTQU",
             "https://www.youtube.com/live/yfzDBgEpTQU?feature=share", "longset://yfzDBgEpTQU", " https://youtube.com/shorts/yfzDBgEpTQU\n"] {
    check(VideoLink(link)?.id, "yfzDBgEpTQU")
}
for text in ["deep house", "", "https://youtube.com.evil.com/watch?v=yfzDBgEpTQU", "https://evil.com/watch?v=yfzDBgEpTQU",
             "https://www.youtube.com/watch?v=short", "https://www.youtube.com/@joesansom", "watch?v=yfzDBgEpTQU"] {
    check(VideoLink(text), nil)
}

check(PlaylistLink("https://www.youtube.com/playlist?list=PLSr_oFUba1jv")?.id, "PLSr_oFUba1jv")
check(PlaylistLink("https://www.youtube.com/watch?v=yfzDBgEpTQU&list=PLSr_oFUba1jv&index=3")?.id, "PLSr_oFUba1jv")
check(PlaylistLink("longset://playlist?list=PLSr_oFUba1jv")?.id, "PLSr_oFUba1jv")
for text in ["https://www.youtube.com/watch?v=yfzDBgEpTQU", "https://www.youtube.com/watch?v=yfzDBgEpTQU&list=RDyfzDBgEpTQU&start_radio=1",
             "https://evil.com/playlist?list=PLSr_oFUba1jv", "https://www.youtube.com/playlist?list=", "deep house"] {
    check(PlaylistLink(text), nil)
}
let playlist = #"{"contents":[{"playlistVideoRenderer":{"videoId":"a","title":{"runs":[{"text":"A"}]},"shortBylineText":{"runs":[{"text":"C"}]},"lengthSeconds":"3921","isPlayable":true}},{"playlistVideoRenderer":{"videoId":"b","title":{"runs":[{"text":"[Private video]"}]},"isPlayable":false}},{"continuationItemRenderer":{"continuationEndpoint":{"continuationCommand":{"token":"more"}}}}]}"#
let page = Catalog.parse(try! JSONSerialization.jsonObject(with: Data(playlist.utf8)))
check(page.videos.map { "\($0.id) \($0.title) \($0.channel) \(Int($0.duration))" }, ["a A C 3921"])
check(page.next, "more")

// Counts and lengths the way YouTube writes them.
check(["1.4M views", "117K", "1,234 views", "91", "1 view", "2.1B views", "No views", "3 weeks ago"].map(Catalog.count),
      [1_400_000, 117_000, 1234, 91, 1, 2_100_000_000, nil, nil])
check(["1:05:21", "3:07", "LIVE", "New", "42"].map(Catalog.seconds), [3921, 187, nil, nil, nil])

func mix(_ id: String, _ channel: String = "", minutes: Double = 60, hoursAgo: Double? = nil, position: Double = 0) -> Video {
    Video(id: id, title: id, channel: channel.isEmpty ? id : channel, duration: minutes * 60, position: position,
          playedAt: hoursAgo.map { .now.addingTimeInterval($0 * -3600) } ?? .distantPast)
}
func next(_ video: Video, _ related: [Video], _ history: [Video] = []) -> [String] {
    Suggestions.upNext(after: video, from: related, history: history).map(\.id)
}
// A mix is followed by a mix, a clip by anything.
check(next(mix("a"), [mix("clip", minutes: 4), mix("b"), mix("a"), mix("c")]), ["b", "c"])
check(next(mix("a", minutes: 4), [mix("clip", minutes: 4), mix("b")]), ["clip", "b"])
check(next(mix("a"), [mix("clip", minutes: 4)]), ["clip"])
// Not back to what was just on, unless there is nothing else.
check(next(mix("b"), [mix("a"), mix("c"), mix("d")], [mix("b", hoursAgo: 0), mix("a", hoursAgo: 1), mix("d", hoursAgo: 48)]), ["c", "d"])
check(next(mix("b"), [mix("a"), mix("c")], [mix("a", hoursAgo: 1), mix("c", hoursAgo: 3)]), ["c", "a"])
check(next(mix("a"), []), [])

// Listened to comes first, the rest only fills in.
check(Suggestions.seeds(from: [mix("x"), mix("y", position: 900), mix("z")]).map(\.id), ["y", "x", "z"])
// Favorites and history take turns, nothing twice.
check(Suggestions.seeds(from: [mix("x"), mix("y", position: 900), mix("f", position: 900), mix("z", position: 900)], favorites: [mix("f"), mix("g"), mix("h")]).map(\.id),
      ["f", "y", "g", "z", "h"])
// Similar to two mixes beats first for one. Heard ones and clips are out, three of a channel at most.
check(Suggestions.rank([[mix("a"), mix("b"), mix("old")], [mix("c"), mix("b"), mix("clip", minutes: 3)]], excluding: [mix("old")]).map(\.id), ["b", "a", "c"])
check(Suggestions.rank([(1...5).map { mix("v\($0)", "One") } + [mix("w")]], excluding: []).map(\.id), ["v1", "v2", "v3", "w"])

// A library saved by 1.1 still opens.
let saved = #"[{"id":"yfzDBgEpTQU","title":"T","channel":"C","duration":60,"chapters":[],"position":0,"playedAt":0}]"#
check(try? JSONDecoder().decode([Video].self, from: Data(saved.utf8)).count, 1)

let sizes: [(CGSize, PlayerLayout.Form)] = [(PlayerLayout.towerSize(style: .cover, shape: .square), .tower), (PlayerLayout.tileSize, .tile), (PlayerLayout.stripSize, .strip),
                                            (PlayerLayout.minimum, .strip), (CGSize(width: 800, height: 420), .stage), (PlayerLayout.panelMinimum, .tower)]
for (size, form) in sizes { check(PlayerLayout(size: size, style: .cover, shape: .square).form, form) }
// The upright window fits its card exactly, whatever the card.
for style in CardStyle.allCases { for shape in CardShape.allCases {
    let layout = PlayerLayout(size: PlayerLayout.towerSize(style: style, shape: shape), style: style, shape: shape)
    check([layout.form == .tower, layout.showsVolume, layout.air < 0.01, layout.card.width == 292], [true, true, true, true])
} }
// In every window the card stays inside and leaves the controls some room.
for style in CardStyle.allCases { for shape in CardShape.allCases {
    for width in stride(from: 270.0, through: 1200, by: 31) { for height in stride(from: 64.0, through: 1200, by: 29) {
        let layout = PlayerLayout(size: CGSize(width: width, height: height), style: style, shape: shape)
        let window = CGRect(x: -0.01, y: -0.01, width: width + 0.02, height: height + 0.02)
        check(window.contains(layout.card), true)
        check(layout.card.width > 40 && layout.card.height > 40, true)
        check(layout.controls.width >= 120, true)
    } }
} }

print(failures == 0 ? "ok" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
