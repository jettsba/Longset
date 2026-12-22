<div align="center">

<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/lockup-dark.png">
    <img src="docs/lockup-light.png" width="300" alt="Longset">
  </picture>
</h1>

A native mini player for YouTube mixes.

[![Latest release](https://img.shields.io/github/v/release/jettsba/Longset?label=download&color=d9001b)](https://github.com/jettsba/Longset/releases/latest)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black?logo=apple)

**English** · [Русский](README.ru.md)

<img src="docs/hero.webp" width="784" alt="Longset playing a deep house mix by gesus8 on a vinyl record">

</div>

The best mixes live on YouTube, in long videos that never make it to streaming services. Longset takes them out of the browser tab and plays them like music.

**This is not a YouTube Music client.** It plays regular YouTube videos: DJ sets, vinyl mixes, focus playlists.

## Features

- **Tracklists.** Timestamps from the description split the timeline into tracks. You see what is playing now, and next and previous jump between tracks.
- **Three cards.** The video itself, its cover, or a spinning record you can rewind by hand.
- **Endless playback.** When a mix ends, a similar one starts. Your own queue goes first, and a link to a YouTube playlist fills it.
- **Search, history and favorites.** Every mix resumes where you left it.
- **For You.** New mixes picked from what you listen to. There is no account, everything stays on your Mac.
- **At home in macOS.** Media keys, Control Center and keyboard shortcuts you can change, some of them working from any app.
- **No ads** in the middle of a mix.
- **And also** a sleep timer, repeat, always on top, English and Russian.

## Any size

Drag the corner and the player rearranges itself: upright, wide, a tile or a thin strip.

<img src="docs/sizes.webp" width="100%" alt="The same mix in an upright player, a wide window, a tile and two strips">

## Everything within reach

The tracklist, the queue and the library open right in the player.

<img src="docs/panels.webp" width="100%" alt="The tracklist, Up Next and the library">

## Install

<p align="center">
  <img src="docs/dmg.webp" width="640" alt="Longset.dmg installer window">
</p>

1. Download `Longset.dmg` from the [latest release](https://github.com/jettsba/Longset/releases/latest).
2. Open it and drag **Longset** to **Applications**.
3. The app isn't notarized by Apple, so the first launch is blocked. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the message about Longset. You only need to do this once.

   Or run this in Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Longset.app
   ```

To play something, paste a YouTube link with ⌘V or find a mix with ⌘F.

## Shortcuts

| Key | Action |
|---|---|
| Space | Play or pause |
| ⌘← ⌘→ | Previous or next track |
| ⌥⌘→ | Next video |
| ← → | 10 seconds back or forward |
| ↑ ↓ | Volume |
| ⌘F | Search and library |
| ⌥⌘U | Up Next |
| ⌘L | Add to favorites |
| ⌘V | Open the link from the clipboard |
| ⌥⌘V | Add the link from the clipboard to the queue |
| ⌘1 ⌘2 ⌘3 | Video, cover, vinyl |
| ⌥⌘1 ⌥⌘2 ⌥⌘3 | Player, tile, strip |

Almost all of them can be changed in **Settings → Keyboard Shortcuts**. Shortcuts that work from any app are set there too.

## Build from source

You need macOS 15 or later and Xcode 26 or later.

```bash
git clone https://github.com/jettsba/Longset.git
cd Longset
xcodebuild -project Longset.xcodeproj -scheme Longset -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Longset.app
```

Or open `Longset.xcodeproj` in Xcode and press ⌘R. `Tests/run.sh` runs the tests, `Scripts/release.sh` builds `Longset.dmg`.

## How it works

Longset opens the regular YouTube page in a `WKWebView`, hides everything except the video and draws native SwiftUI controls around it. A small script, [`bridge.js`](Longset/Web/bridge.js), connects the page to the app. There are no API keys and nothing is downloaded. Ads are removed by [`adblock.js`](Longset/Web/adblock.js), a switch in Settings turns it off.

With the cover or the record on, the video loads in 144p to save traffic. The sound stays the same.

If YouTube changes its page and something stops working, please [open an issue](https://github.com/jettsba/Longset/issues).

## Credits

The mix on the screenshots is [a deep house mix](https://www.youtube.com/watch?v=DknqcPA8FHI) by [gesus8](https://www.youtube.com/@gesus8). Mixes like these are why this player exists, go listen to them.

## Disclaimer

This is an unofficial app. It is not affiliated with, endorsed by or sponsored by YouTube or Google. YouTube is a trademark of Google LLC.

---

<div align="center">

Crafted by [jettsba](https://jettsba.dev) · Released under the [MIT License](LICENSE)

</div>
