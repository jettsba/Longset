import SwiftUI

/// A record with the thumbnail for a label. Turns while the mix plays,
/// and dragging it round moves the timeline along.
struct VinylView: NSViewRepresentable {
    let player: Player

    func makeNSView(context: Context) -> RecordView {
        let view = RecordView()
        view.onScrub = { [player] in player.scrubTime = $0 }
        view.onRelease = { [player] in player.endScrub() }
        view.onClick = { [player] in player.toggle() }
        return view
    }

    func updateNSView(_ view: RecordView, context: Context) {
        let duration = player.duration
        view.label = player.artwork?.square
        view.gaps = duration > 0 ? player.chapters.map { $0.start / duration } : []
        view.time = player.time
        view.duration = player.isAd ? 0 : duration
        view.isSpinning = player.status == .playing && !player.isStalled
    }
}

final class RecordView: NSView {
    var onScrub: ((Double) -> Void)?
    var onRelease: (() -> Void)?
    var onClick: (() -> Void)?

    var label: NSImage? { didSet { if label !== oldValue { labelLayer.contents = label } } }
    var gaps: [Double] = [] { didSet { if gaps != oldValue { drawGrooves() } } }
    var time = 0.0
    var duration = 0.0
    var isSpinning = false {
        didSet { if isSpinning != oldValue, grab == nil { isSpinning ? spinUp() : spinDown() } }
    }

    private let shadowLayer = CALayer()
    private let record = CALayer()
    private let grooves = CALayer()
    private let labelLayer = CALayer()
    private let sheen = CAGradientLayer()

    /// Seconds for one turn. A real record takes 1.8, with a picture on it that is too much to look at.
    private let turn = 9.0
    private var speed: Double { 2 * .pi / turn }

    private struct Grab {
        var angle: Double
        let rotation: Double
        let time: Double
        var turned = 0.0
    }
    private var grab: Grab?
    private var pressed: CGPoint?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        guard let root = layer else { return }
        root.masksToBounds = false
        for item in [shadowLayer, record, sheen] { root.addSublayer(item) }
        for item in [grooves, labelLayer] { record.addSublayer(item) }

        labelLayer.contentsGravity = .resizeAspectFill
        labelLayer.masksToBounds = true
        labelLayer.backgroundColor = NSColor.darkGray.cgColor

        // Light stays where the lamp is, only the record turns under it.
        sheen.type = .conic
        sheen.startPoint = CGPoint(x: 0.5, y: 0.5)
        sheen.endPoint = CGPoint(x: 0.8, y: 0)
        let light = [0, 0.16, 0, 0, 0.05, 0, 0.13, 0, 0, 0.04, 0]
        sheen.colors = light.map { NSColor.white.withAlphaComponent($0).cgColor }
        sheen.locations = [0, 0.06, 0.14, 0.27, 0.33, 0.4, 0.56, 0.65, 0.78, 0.85, 1]

        shadowLayer.shadowOpacity = 0.45
        shadowLayer.shadowRadius = 16
        shadowLayer.shadowOffset = CGSize(width: 0, height: 10)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: Drawing

    private var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    private var radius: Double { max(0, min(bounds.width, bounds.height) / 2) }
    private var labelRadius: Double { radius * 0.36 }
    private var playable: ClosedRange<Double> { radius * 0.42 ... radius * 0.95 }

    override func layout() {
        super.layout()
        guard bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let disc = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        record.bounds = CGRect(origin: .zero, size: disc.size)
        record.position = center
        grooves.frame = record.bounds
        labelLayer.frame = record.bounds.insetBy(dx: radius - labelRadius, dy: radius - labelRadius)
        labelLayer.cornerRadius = labelRadius
        sheen.frame = disc
        let ring = CAShapeLayer()
        let path = CGMutablePath()
        path.addEllipse(in: sheen.bounds.insetBy(dx: 1, dy: 1))
        path.addEllipse(in: sheen.bounds.insetBy(dx: radius - labelRadius, dy: radius - labelRadius))
        ring.path = path
        ring.fillRule = .evenOdd
        sheen.mask = ring
        shadowLayer.frame = bounds
        shadowLayer.shadowPath = CGPath(ellipseIn: disc, transform: nil)
        drawHole()
        drawGrooves()
        CATransaction.commit()
        if isSpinning, record.animation(forKey: "spin") == nil { spinUp() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Core Animation drops the spin when the view leaves the window.
        if window != nil, isSpinning, record.animation(forKey: "spin") == nil { spinUp() }
    }

    private func drawHole() {
        let hole = labelLayer.sublayers?.first as? CAShapeLayer ?? CAShapeLayer()
        if hole.superlayer == nil { labelLayer.addSublayer(hole) }
        let middle = CGPoint(x: labelRadius, y: labelRadius)
        hole.path = CGPath(ellipseIn: CGRect(x: middle.x, y: middle.y, width: 0, height: 0).insetBy(dx: -labelRadius * 0.08, dy: -labelRadius * 0.08), transform: nil)
        hole.fillColor = NSColor(white: 0.08, alpha: 1).cgColor
        hole.strokeColor = NSColor.white.withAlphaComponent(0.25).cgColor
        hole.lineWidth = 1
    }

    /// How far from the center this part of the mix is, on the way from the edge to the label.
    private func distance(at progress: Double) -> Double {
        playable.upperBound - (playable.upperBound - playable.lowerBound) * min(1, max(0, progress))
    }

    private func drawGrooves() {
        guard radius > 0 else { return }
        let scale = window?.backingScaleFactor ?? 2
        let side = radius * 2
        guard let context = CGContext(data: nil, width: Int(side * scale), height: Int(side * scale), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.scaleBy(x: scale, y: scale)
        let middle = CGPoint(x: radius, y: radius)
        let circle = { (r: Double) in CGRect(x: middle.x - r, y: middle.y - r, width: r * 2, height: r * 2) }
        context.setFillColor(CGColor(gray: 0.055, alpha: 1))
        context.fillEllipse(in: circle(radius - 0.5))

        // Same pattern every time, or the record would flicker while the window is resized.
        var seed: UInt32 = 33
        var r = playable.lowerBound
        context.setLineWidth(0.5)
        while r < playable.upperBound {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            context.setStrokeColor(CGColor(gray: 1, alpha: 0.03 + 0.08 * Double(seed >> 16) / 65535))
            context.strokeEllipse(in: circle(r))
            r += 1.25
        }
        // The smooth bands between tracks, where they are in the mix.
        context.setLineWidth(1.6)
        context.setStrokeColor(CGColor(gray: 0.02, alpha: 1))
        let bands = gaps.count <= 40 ? gaps.filter { $0 > 0.01 } : []
        for gap in bands { context.strokeEllipse(in: circle(distance(at: gap))) }
        context.setLineWidth(0.5)
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.2))
        for gap in bands { context.strokeEllipse(in: circle(distance(at: gap) - 0.9)) }
        context.strokeEllipse(in: circle(radius - 1))
        grooves.contents = context.makeImage()
        grooves.contentsScale = scale
    }

    // MARK: Spinning

    private var rotation: Double {
        ((record.presentation() ?? record).value(forKeyPath: "transform.rotation.z") as? NSNumber)?.doubleValue ?? 0
    }

    private func hold(at angle: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        record.removeAllAnimations()
        record.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        CATransaction.commit()
    }

    private func spinUp() {
        let from = rotation
        hold(at: from)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        // The rising speed ends exactly at the one the steady spin has: twice the average, by the curve.
        let time = 1.8, way = speed * time / 2
        let start = CABasicAnimation(keyPath: "transform.rotation.z")
        start.fromValue = from
        start.toValue = from + way
        start.duration = time
        start.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.75, 0.5)
        let steady = CABasicAnimation(keyPath: "transform.rotation.z")
        steady.fromValue = from + way
        steady.toValue = from + way + .pi * 2
        steady.duration = turn
        steady.repeatCount = .infinity
        steady.beginTime = record.convertTime(CACurrentMediaTime(), from: nil) + time
        record.add(start, forKey: "start")
        record.add(steady, forKey: "spin")
    }

    private func spinDown() {
        let from = rotation
        // Starts at the speed the record has, the curve falls 1.72 times faster than on average.
        let time = 1.1, way = record.animation(forKey: "spin") == nil ? 0 : speed * time / 1.72
        hold(at: from + way)
        guard way > 0 else { return }
        let stop = CABasicAnimation(keyPath: "transform.rotation.z")
        stop.fromValue = from
        stop.toValue = from + way
        stop.duration = time
        stop.timingFunction = CAMediaTimingFunction(name: .easeOut)
        record.add(stop, forKey: "stop")
    }

    // MARK: Dragging

    /// A whole mix takes a dozen turns by hand, a short video fewer.
    private var secondsPerTurn: Double { max(30, duration / 12) }

    private func angle(of event: NSEvent) -> Double {
        let point = convert(event.locationInWindow, from: nil)
        return atan2(point.y - center.y, point.x - center.x)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - center.x, point.y - center.y) <= radius else {
            window?.performDrag(with: event)
            return
        }
        // The record goes on turning until the hand really moves, so a click never nudges it.
        pressed = point
    }

    override func mouseDragged(with event: NSEvent) {
        if grab == nil {
            let point = convert(event.locationInWindow, from: nil)
            guard let pressed, duration > 0, hypot(point.x - pressed.x, point.y - pressed.y) > 4 else { return }
            let current = rotation
            hold(at: current)
            grab = Grab(angle: angle(of: event), rotation: current, time: time)
            onScrub?(time)
            return
        }
        guard var held = grab else { return }
        let now = angle(of: event)
        var step = now - held.angle
        if step > .pi { step -= 2 * .pi }
        if step < -.pi { step += 2 * .pi }
        held.angle = now
        // Stops at both ends of the mix.
        let turns = { (seconds: Double) in seconds / self.secondsPerTurn * 2 * .pi }
        held.turned = min(max(held.turned + step, turns(-held.time)), turns(duration - 1 - held.time))
        grab = held
        hold(at: held.rotation + held.turned)
        onScrub?(held.time + held.turned / (2 * .pi) * secondsPerTurn)
    }

    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        guard grab != nil else {
            if pressed != nil { onClick?() }
            return
        }
        grab = nil
        onRelease?()
        if isSpinning { spinUp() }
    }
}
