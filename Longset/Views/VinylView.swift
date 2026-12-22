import SwiftUI

/// A record with the thumbnail for a label. Turns at 33⅓ while the mix plays,
/// the needle moves inwards with the time, and dragging the record rewinds it.
struct VinylView: NSViewRepresentable {
    let player: Player

    func makeNSView(context: Context) -> RecordView {
        let view = RecordView()
        view.onScrub = { [player] in player.seek(to: player.time + $0) }
        view.onClick = { [player] in player.toggle() }
        return view
    }

    func updateNSView(_ view: RecordView, context: Context) {
        let duration = player.duration
        view.label = player.artwork?.square
        view.gaps = duration > 0 ? player.chapters.map { $0.start / duration } : []
        view.progress = duration > 0 ? player.time / duration : 0
        view.isSpinning = player.status == .playing && !player.isStalled
    }
}

final class RecordView: NSView {
    var onScrub: ((Double) -> Void)?
    var onClick: (() -> Void)?

    var label: NSImage? { didSet { if label !== oldValue { labelLayer.contents = label } } }
    var gaps: [Double] = [] { didSet { if gaps != oldValue { drawGrooves() } } }
    var progress = 0.0 { didSet { if abs(progress - oldValue) > 0.0002 { placeArm() } } }
    var isSpinning = false {
        didSet { if isSpinning != oldValue, grab == nil { isSpinning ? spinUp() : spinDown() } }
    }

    private let shadowLayer = CALayer()
    private let record = CALayer()
    private let grooves = CALayer()
    private let labelLayer = CALayer()
    private let sheen = CAGradientLayer()
    private let arm = CALayer()
    private let armShape = CAShapeLayer()
    private let headShape = CAShapeLayer()

    /// One turn at 33⅓ rpm.
    private let turn = 60 / (100.0 / 3)
    /// How much of the mix one turn by hand covers.
    private let secondsPerTurn = 60.0
    private var grab: (angle: Double, rotation: Double, turned: Double, moved: Bool)?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        guard let root = layer else { return }
        root.masksToBounds = false
        for item in [shadowLayer, record, sheen, arm] { root.addSublayer(item) }
        for item in [grooves, labelLayer] { record.addSublayer(item) }
        for item in [armShape, headShape] { arm.addSublayer(item) }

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
    private var radius: Double { max(0, min(bounds.width, bounds.height) / 2 * 0.97) }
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
        drawArm()
        placeArm()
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

    /// Distance from the center the needle is at, on its way from the edge to the label.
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

    // MARK: Tonearm

    private var pivot: CGPoint { CGPoint(x: center.x + radius * 0.93, y: center.y - radius * 0.9) }
    private var armLength: Double { radius * 1.12 }
    /// Everything on the arm is measured for a record of this radius.
    private var armScale: Double { radius / 142 }

    private func drawArm() {
        arm.bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
        arm.anchorPoint = .zero
        arm.position = pivot
        arm.shadowOpacity = 0.5
        arm.shadowRadius = 4
        arm.shadowOffset = CGSize(width: 2, height: 4)

        // Drawn pointing right from the pivot, turned into place by placeArm.
        let tube = CGMutablePath()
        let k = armScale
        tube.move(to: CGPoint(x: -16 * k, y: 0))
        tube.addLine(to: CGPoint(x: armLength - 16 * k, y: 0))
        armShape.path = tube
        armShape.strokeColor = NSColor(white: 0.86, alpha: 1).cgColor
        armShape.lineWidth = 3 * k
        armShape.lineCap = .round

        let head = CGMutablePath()
        head.addRoundedRect(in: CGRect(x: armLength - 20 * k, y: -4.5 * k, width: 22 * k, height: 9 * k), cornerWidth: 2.5 * k, cornerHeight: 2.5 * k)
        head.addRoundedRect(in: CGRect(x: -24 * k, y: -5.5 * k, width: 13 * k, height: 11 * k), cornerWidth: 3 * k, cornerHeight: 3 * k)
        head.addEllipse(in: CGRect(x: -8 * k, y: -8 * k, width: 16 * k, height: 16 * k))
        headShape.path = head
        headShape.fillColor = NSColor(white: 0.72, alpha: 1).cgColor
        headShape.strokeColor = NSColor(white: 1, alpha: 0.5).cgColor
        headShape.lineWidth = 0.5
    }

    private func placeArm() {
        guard radius > 0 else { return }
        let toCenter = CGPoint(x: center.x - pivot.x, y: center.y - pivot.y)
        let reach = hypot(toCenter.x, toCenter.y)
        let target = distance(at: progress)
        // The angle at the pivot of a triangle whose three sides are known.
        let cosine = (reach * reach + armLength * armLength - target * target) / (2 * reach * armLength)
        let angle = atan2(toCenter.y, toCenter.x) - acos(min(1, max(-1, cosine)))
        arm.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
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
        // Half a turn at a rising speed ends exactly at the speed the steady spin has.
        let start = CABasicAnimation(keyPath: "transform.rotation.z")
        start.fromValue = from
        start.toValue = from + .pi
        start.duration = turn
        start.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.75, 0.5)
        let steady = CABasicAnimation(keyPath: "transform.rotation.z")
        steady.fromValue = from + .pi
        steady.toValue = from + .pi * 3
        steady.duration = turn
        steady.repeatCount = .infinity
        steady.beginTime = record.convertTime(CACurrentMediaTime(), from: nil) + turn
        record.add(start, forKey: "start")
        record.add(steady, forKey: "spin")
    }

    private func spinDown() {
        let from = rotation
        let to = from + .pi / 3
        hold(at: to)
        let stop = CABasicAnimation(keyPath: "transform.rotation.z")
        stop.fromValue = from
        stop.toValue = to
        stop.duration = 0.7
        stop.timingFunction = CAMediaTimingFunction(name: .easeOut)
        record.add(stop, forKey: "stop")
    }

    // MARK: Scratching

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
        let current = rotation
        hold(at: current)
        grab = (angle(of: event), current, 0, false)
    }

    override func mouseDragged(with event: NSEvent) {
        guard var held = grab else { return }
        let now = angle(of: event)
        var step = now - held.angle
        if step > .pi { step -= 2 * .pi }
        if step < -.pi { step += 2 * .pi }
        held.angle = now
        held.turned += step
        if abs(held.turned) > 0.04 { held.moved = true }
        grab = held
        hold(at: held.rotation + held.turned)
    }

    override func mouseUp(with event: NSEvent) {
        guard let held = grab else { return }
        grab = nil
        if held.moved { onScrub?(held.turned / (2 * .pi) * secondsPerTurn) }
        // A click changes isSpinning, which moves the record on from here by itself.
        if isSpinning { spinUp() }
        if !held.moved { onClick?() }
    }
}
