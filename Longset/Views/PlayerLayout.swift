import Foundation

/// The player takes one of four forms, whichever suits the window it was stretched into.
struct PlayerLayout: Equatable {
    enum Form {
        /// An upright player: the card on top, everything else below.
        case tower
        /// The card on the left, everything else on the right.
        case stage
        /// Nothing but the card, controls appear over it.
        case tile
        /// One low row.
        case strip
    }

    /// An upright window with nothing to spare around this card.
    static func towerSize(style: CardStyle, shape: CardShape) -> CGSize {
        let side = 340 - margin * 2
        return CGSize(width: 340, height: top + side * (shape == .wide && style != .vinyl ? 9.0 / 16 : 1) + full)
    }
    /// The bar with the window buttons, with some air under it.
    private static let top = 48.0
    private static let margin = 24.0
    /// What the controls of an upright player take, with the volume and without.
    private static let full = 240.0, short = 206.0
    static let tileSize = CGSize(width: 260, height: 260)
    static let stripSize = CGSize(width: 460, height: 92)
    static let minimum = CGSize(width: 270, height: 64)
    static let maximum = CGSize(width: 1200, height: 1200)
    /// What the library and the tracklist need to be of any use.
    static let panelMinimum = CGSize(width: 320, height: 440)

    let form: Form
    let card: CGRect
    /// Where everything but the card goes.
    let controls: CGRect
    let cornerRadius: Double
    let showsVolume: Bool
    /// Height an upright player has to spread between its controls.
    private(set) var air = 0.0

    init(size: CGSize, style: CardStyle, shape: CardShape) {
        let (width, height) = (size.width, size.height)
        // A record is round whatever the shape says.
        let isWide = shape == .wide && style != .vinyl
        let ratio = isWide ? 9.0 / 16 : 1

        if height < 190, width >= height * 2 {
            form = .strip
            let inset = max(8, height * 0.11)
            let side = height - inset * 2
            let cardWidth = isWide && width >= height * 3 ? side / ratio : side
            card = CGRect(x: inset, y: inset, width: cardWidth, height: side)
            let left = card.maxX + max(12, inset)
            controls = CGRect(x: left, y: 0, width: max(0, width - left - inset - 4), height: height)
            cornerRadius = max(6, side * 0.1)
            showsVolume = width >= 680
        } else if width >= 520, width > height * 1.25 {
            form = .stage
            let top = 40.0, margin = 28.0
            let side = min(height - top - margin, (width - margin * 3) * 0.52 * (isWide ? ratio : 1))
            card = CGRect(x: margin, y: top + (height - top - margin - side) / 2, width: side / ratio, height: side)
            let left = card.maxX + margin
            controls = CGRect(x: left, y: 0, width: width - left - margin, height: height)
            cornerRadius = 12
            showsVolume = height >= 280
        } else {
            let (top, margin, full, short) = (Self.top, Self.margin, Self.full, Self.short)
            let smallest = 120.0
            let room = height - top
            if room - short >= smallest {
                form = .tower
                showsVolume = room - full >= smallest
                let below = showsVolume ? full : short
                let side = min(width - margin * 2, (room - below) / ratio)
                let spare = room - below - side * ratio
                air = min(spare, 72)
                // In a very tall window the card comes down to the controls.
                card = CGRect(x: (width - side) / 2, y: top + (spare - air) * 0.45, width: side, height: side * ratio)
                controls = CGRect(x: margin, y: card.maxY, width: width - margin * 2, height: height - card.maxY)
                cornerRadius = 12
            } else {
                form = .tile
                showsVolume = false
                card = style == .vinyl ? CGRect(origin: .zero, size: size).insetBy(dx: 10, dy: 10) : CGRect(origin: .zero, size: size)
                controls = CGRect(origin: .zero, size: size)
                cornerRadius = 0
            }
        }
    }

    /// The same upright window around a card of another shape.
    static func towerHeight(width: Double, height: Double, from old: (CardStyle, CardShape), to new: (CardStyle, CardShape)) -> Double? {
        let size = CGSize(width: width, height: height)
        let before = PlayerLayout(size: size, style: old.0, shape: old.1)
        guard before.form == .tower else { return nil }
        let ratio = { (style: CardStyle, shape: CardShape) in shape == .wide && style != .vinyl ? 9.0 / 16 : 1.0 }
        let change = before.card.width * (ratio(new.0, new.1) - ratio(old.0, old.1))
        return change == 0 ? nil : height + change
    }
}
