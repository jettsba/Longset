<div align="center">

<img src="docs/icon.svg" width="128" alt="">

# Longset

Desktop mini player for YouTube mixes

<img src="docs/screenshot.png" width="620" alt="Longset with the vinyl card and with the cover card">

</div>

**This is not a YouTube Music client.** Longset plays regular YouTube videos: long DJ sets, vinyl mixes, "lock in" playlists, everything that never makes it to streaming services. It just looks and works like a music player.

## Features

- **Three cards:** the video itself, its cover, or a spinning record with the cover on the label. Drag the record to rewind.
- **Tracklists:** timestamps from the description split the timeline into tracks, next and previous jump between them.
- **Any size:** upright player, wide window, small tile or a thin strip. Just resize it.
- **System player:** shows up in macOS Now Playing and responds to its controls.
- **Endless playback:** when a mix ends, a similar one starts. Swipe up to see what is next and what else is similar.
- **Search and history,** with a filter for videos longer than 20 minutes.
- **For You:** mixes picked by your history. No account, the history stays on your Mac.
- **No ads** in the middle of a mix.
- **Also:** remembers where you stopped, sleep timer, repeat, always on top, English and Russian.

With the cover or the record on, the video loads in 144p to save traffic. The audio stream stays the same.

## Shortcuts

| Key | Action |
|---|---|
| Space | Play or pause |
| ← → | 10 seconds back or forward |
| ⌘← ⌘→ | Previous or next track |
| ↑ ↓ | Volume |
| ⌘F | Search and history |
| ⌥⌘U | Up next |
| ⌘V | Open a link from the clipboard |
| ⌘1 ⌘2 ⌘3 | Video, cover, vinyl |
| ⌥⌘1 ⌥⌘2 ⌥⌘3 | Player, tile, strip |

## Build

Requires macOS 15 or later and Xcode 26 or later.

```sh
git clone https://github.com/jettsba/longset.git
cd longset
xcodebuild -project Longset.xcodeproj -scheme Longset -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Longset.app
```

Or open `Longset.xcodeproj` in Xcode and press ⌘R. `Tests/run.sh` checks tracklists, links, layouts and suggestions.

## How it works

Longset opens the regular YouTube page in a `WKWebView`, hides everything except the video and draws native SwiftUI controls on top. The page and the app talk through a small script, [`bridge.js`](Longset/Web/bridge.js). No API keys and no downloading. A second script, [`adblock.js`](Longset/Web/adblock.js), removes the ads, and a switch in Settings turns it off.

If YouTube changes its page and something stops working, please [open an issue](https://github.com/jettsba/longset/issues).

## Disclaimer

This is an unofficial app. It is not affiliated with, endorsed by or sponsored by YouTube or Google.

---

<div align="center">

Crafted by [casheaterr](https://t.me/casheaterr) · Released under the [MIT License](LICENSE)

</div>
