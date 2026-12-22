import SwiftUI

/// What the card at the top of the player shows.
enum CardStyle: String, CaseIterable, Identifiable {
    case video, cover, vinyl
    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .video: "Video"
        case .cover: "Cover"
        case .vinyl: "Vinyl"
        }
    }
}

enum CardShape: String, CaseIterable, Identifiable {
    case square, wide
    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .square: "Square"
        case .wide: "16:9"
        }
    }
}

enum Preference {
    static let style = "cardStyle"
    static let shape = "cardShape"
    static let ambient = "ambientBackground"
    static let floating = "keepOnTop"
    static let resume = "resumePlayback"
    static let blocksAds = "blockAds"
    static let longOnly = "searchLongOnly"
    static let volume = "volume"
    static let repeats = "repeat"
    static let endless = "endlessPlayback"
    static let hotkeys = "hotkeys"

    static var card: (style: CardStyle, shape: CardShape) {
        let defaults = UserDefaults.standard
        return (defaults.string(forKey: style).flatMap(CardStyle.init) ?? .video,
                defaults.string(forKey: shape).flatMap(CardShape.init) ?? .wide)
    }

    static func register() {
        UserDefaults.standard.register(defaults: [
            style: CardStyle.video.rawValue, shape: CardShape.wide.rawValue,
            ambient: true, floating: false, resume: true, blocksAds: true, longOnly: true, volume: 1.0, repeats: false, endless: true,
            // There is nothing to see in full screen.
            "NSFullScreenMenuItemEverywhere": false,
        ])
    }
}
