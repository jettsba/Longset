import SwiftUI

/// The timeline, cut where one track of the mix ends and the next begins.
struct Scrubber: View {
    var showsTimes = true
    @Environment(Player.self) private var player
    @State private var dragged: Double?
    @State private var hovered: Double?

    private var fraction: Double {
        dragged ?? (player.duration > 0 ? player.time / player.duration : 0)
    }

    private var cuts: [Double] {
        // Past this many the bar would be more gap than bar.
        guard player.duration > 0, player.chapters.count <= 70 else { return [] }
        return player.chapters.map { $0.start / player.duration }.filter { $0 > 0.005 && $0 < 0.995 }
    }

    var body: some View {
        let shown = fraction * player.duration
        VStack(spacing: 5) {
            Bar(value: fraction, isActive: dragged != nil || hovered != nil, cuts: cuts)
                .overlay {
                    GeometryReader { geometry in
                        Color.clear.contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0)
                                .onChanged { dragged = position($0.location.x, geometry.size.width) }
                                .onEnded { drag in
                                    player.seek(to: position(drag.location.x, geometry.size.width) * player.duration)
                                    dragged = nil
                                })
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let point): hovered = position(point.x, geometry.size.width)
                                case .ended: hovered = nil
                                }
                            }
                            .overlay(alignment: .topLeading) {
                                if let target = dragged ?? hovered, player.duration > 0, !player.isAd {
                                    Tip(time: target * player.duration, track: player.chapter(at: target * player.duration)?.title)
                                        .modifier(TipPosition(x: target * geometry.size.width, width: geometry.size.width))
                                }
                            }
                    }
                    .padding(.vertical, -6)
                }
            if showsTimes { HStack {
                Text(shown.clock)
                Spacer()
                Text(player.isLive ? "LIVE" : "-" + (player.duration - shown).clock)
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary) }
        }
        .disabled(player.video == nil || player.isAd)
        .opacity(player.isAd ? 0.4 : 1)
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue(shown.clock)
        .accessibilityAdjustableAction { player.skip(by: $0 == .increment ? 30 : -30) }
    }

    private func position(_ x: Double, _ width: Double) -> Double { min(1, max(0, x / width)) }
}

private struct Tip: View {
    let time: Double
    let track: String?

    var body: some View {
        HStack(spacing: 6) {
            Text(time.clock).monospacedDigit().fontWeight(.semibold)
            if let track { Text(track).lineLimit(1).truncationMode(.tail).opacity(0.7) }
        }
        .font(.system(size: 11))
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        // Lies over the title, so it lets nothing through.
        .foregroundStyle(.white)
        .background(Color(white: 0.13), in: .capsule)
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        .frame(maxWidth: 240)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Keeps the tip above the pointer and inside the window.
private struct TipPosition: ViewModifier {
    let x: Double
    let width: Double
    @State private var size = CGSize.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .offset(x: min(max(x - size.width / 2, -8), width - size.width + 8), y: -size.height - 4)
            .allowsHitTesting(false)
    }
}
