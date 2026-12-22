#!/bin/sh
# Checks for the parts that need no window: tracklists, links, layouts, suggestions.
set -e
cd "$(dirname "$0")/.."
out=$(mktemp -d)
xcrun --sdk macosx swiftc -swift-version 5 -enable-bare-slash-regex -o "$out/tests" Tests/main.swift \
    Longset/Video.swift Longset/Tracklist.swift Longset/Preferences.swift Longset/Views/PlayerLayout.swift \
    Longset/Suggestions.swift Longset/Catalog.swift Longset/YouTubePage.swift
"$out/tests"
