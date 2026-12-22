import SwiftUI
import WebKit

struct CardView: View {
    let style: CardStyle
    let cornerRadius: Double
    /// Whether the card steps back while paused.
    let settles: Bool
    @Environment(Player.self) private var player

    /// An ad always shows as it is: its skip button is the only way past it.
    private var showsPage: Bool { player.isAd || (style == .video && player.hasPicture) }
    private var isVinyl: Bool { style == .vinyl && !player.isAd }

    var body: some View {
        ZStack {
            // Stays in the window in every style, the sound comes from here.
            ZStack {
                PageView(page: player.page)
                Rectangle().fill(.black)
                    .overlay {
                        if let artwork = player.artwork {
                            Image(nsImage: artwork.image).resizable().scaledToFill()
                        }
                    }
                    .clipped()
                    .opacity(showsPage ? 0 : 1)
                    .allowsHitTesting(!player.isAd)
            }
            .clipShape(.rect(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(.white.opacity(cornerRadius > 0 ? 0.08 : 0))
            }
            .shadow(color: .black.opacity(player.isPlaying ? 0.35 : 0.2), radius: player.isPlaying ? 18 : 10, y: player.isPlaying ? 10 : 5)
            .opacity(isVinyl ? 0 : 1)

            if isVinyl {
                VinylView(player: player)
                    .transition(.opacity.combined(with: .scale(0.94)))
            } else if !player.isAd {
                // Covers the page, so that a click plays or pauses instead of reaching YouTube.
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { player.toggle() }
                    .gesture(WindowDragGesture())
            }
        }
        .scaleEffect(player.isPlaying || isVinyl || !settles ? 1 : 0.9)
        .animation(.spring(duration: 0.45, bounce: 0.25), value: player.isPlaying)
        .animation(.easeInOut(duration: 0.3), value: style)
        .animation(.easeInOut(duration: 0.3), value: showsPage)
        .accessibilityElement(children: player.isAd ? .contain : .ignore)
        .accessibilityLabel(player.video?.title ?? "")
    }
}

private struct PageView: NSViewRepresentable {
    let page: YouTubePage

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        page.view.frame = container.bounds
        page.view.autoresizingMask = [.width, .height]
        container.addSubview(page.view)
        return container
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
