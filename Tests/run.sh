#!/bin/sh
# Checks for the parts that need no window: tracklists, links, layouts, suggestions, playlists.
set -e
cd "$(dirname "$0")/.."
out=$(mktemp -d)
xcrun --sdk macosx swiftc -swift-version 5 -enable-bare-slash-regex -o "$out/tests" Tests/main.swift \
    Longset/Video.swift Longset/Tracklist.swift Longset/Preferences.swift Longset/Views/PlayerLayout.swift \
    Longset/Suggestions.swift Longset/Catalog.swift Longset/YouTubePage.swift Longset/Library.swift
"$out/tests"
