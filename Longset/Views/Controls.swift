import SwiftUI

/// Shrinks under the finger, the way buttons in Music do.
struct PressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.3)
            .animation(.spring(duration: 0.25, bounce: 0.35), value: configuration.isPressed)
    }
}

struct HoverCircle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered ? .primary : .secondary)
            .background(.primary.opacity(configuration.isPressed ? 0.18 : isHovered ? 0.1 : 0), in: .circle)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

struct IconButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let action: () -> Void

    init(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(HoverCircle())
        .help(label)
        .accessibilityLabel(label)
    }
}

/// One line that scrolls when it does not fit.
struct Marquee: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PlayerScreen.self) private var screen
    @State private var textWidth = 0.0
    @State private var width = 0.0
    @State private var offset = 0.0
    private let gap = 40.0

    private var scrolls: Bool { textWidth > width + 1 && width > 0 && !reduceMotion }

    var body: some View {
        // Sets the height and takes whatever width there is.
        Text(verbatim: " ")
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: .leading) {
                HStack(spacing: gap) {
                    Text(text).fixedSize(horizontal: !reduceMotion, vertical: false)
                        .onGeometryChange(for: Double.self) { $0.size.width } action: { textWidth = $0 }
                    if scrolls { Text(text).fixedSize() }
                }
                .lineLimit(1)
                .offset(x: offset)
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(offset == 0 ? 1 : 0), .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 12)
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(scrolls ? 0 : 1)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 20)
                }
            }
            .task(id: "\(text)\(scrolls)\(textWidth)\(screen.isInSight)") { await scroll() }
            .accessibilityElement()
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isStaticText)
    }

    private func scroll() async {
        // With an animation of its own, or the one in progress would go on.
        withAnimation(.linear(duration: 0)) { offset = 0 }
        guard screen.isInSight else { return }
        while scrolls, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            let distance = textWidth + gap
            let duration = distance / 32
            withAnimation(.linear(duration: duration)) { offset = -distance }
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            offset = 0
        }
    }
}

/// The bar both sliders share: no knob, grows while it is held or hovered.
struct Bar: View {
    var value: Double
    var isActive: Bool
    /// Where to cut the bar, as fractions of its length.
    var cuts: [Double] = []

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Rectangle().fill(.primary.opacity(0.18))
                Rectangle().fill(.primary.opacity(isActive ? 0.95 : 0.65))
                    .frame(width: max(0, min(1, value)) * width)
            }
            .mask {
                Canvas { context, size in
                    context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2), with: .color(.black))
                    context.blendMode = .destinationOut
                    for cut in cuts {
                        context.fill(Path(CGRect(x: cut * size.width - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(.black))
                    }
                }
            }
        }
        .frame(height: isActive ? 10 : 6)
        .frame(height: 12)
        .animation(.spring(duration: 0.25, bounce: 0.2), value: isActive)
    }
}

struct BarSlider: View {
    @Binding var value: Double
    @State private var isActive = false
    @State private var isHovered = false

    var body: some View {
        Bar(value: value, isActive: isActive || isHovered)
            .overlay {
                GeometryReader { geometry in
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { drag in
                                isActive = true
                                value = min(1, max(0, drag.location.x / geometry.size.width))
                            }
                            .onEnded { _ in isActive = false })
                }
                .padding(.vertical, -6)
            }
            .onHover { isHovered = $0 }
            .accessibilityElement()
            .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                value = min(1, max(0, value + (direction == .increment ? 0.1 : -0.1)))
            }
    }
}

extension Double {
    /// 1:02:03 or 2:03.
    var clock: String {
        let seconds = Int(max(0, self).rounded(.down))
        let (h, m, s) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
