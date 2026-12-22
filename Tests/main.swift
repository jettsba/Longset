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

let sizes: [(CGSize, PlayerLayout.Form)] = [(PlayerLayout.towerSize, .tower), (PlayerLayout.tileSize, .tile), (PlayerLayout.stripSize, .strip),
                                            (PlayerLayout.minimum, .strip), (CGSize(width: 800, height: 420), .stage), (PlayerLayout.panelMinimum, .tower)]
for (size, form) in sizes { check(PlayerLayout(size: size, style: .cover, shape: .square).form, form) }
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
