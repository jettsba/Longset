import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    lazy var player = Player()
    private(set) lazy var screen = PlayerScreen()
    private var window: NSWindow?
    private var observer: NSObjectProtocol?

    override init() {
        Preference.register()
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeWindow()
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            return self.swipe(event) ? nil : event
        }
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyPreferences() }
        }
    }

    // Music goes on with the window closed, the Dock icon brings it back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window?.makeKeyAndOrderFront(nil)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        player.saveProgress(force: true)
        // The size for the lists is not the one to come back to.
        if let before = sizeBeforePanel, window?.frame.size == before.grown {
            resize(to: before.old, animate: false)
            window?.saveFrame(usingName: "Player")
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where open(url.absoluteString) { return }
    }

    // MARK: Window

    private func makeWindow() {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: PlayerLayout.towerSize(style: Preference.card.style, shape: Preference.card.shape)),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Longset"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Empty, it only moves the window buttons off the rounded corner.
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unifiedCompact
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenNone)
        window.minSize = PlayerLayout.minimum
        window.maxSize = PlayerLayout.maximum
        let content = NSHostingView(rootView: PlayerView().environment(player).environment(screen))
        // The window decides the size, the player adapts to it.
        content.sizingOptions = []
        window.contentView = content
        window.center()
        window.setFrameAutosaveName("Player")
        self.window = window

        screen.resize = { [weak self] in self?.resize(to: $0) }
        screen.onChange = { [weak self] in self?.updateButtons() }
        screen.onPanel = { [weak self] in self?.makeRoom(for: $0) }
        applyPreferences()
        updateButtons()
        window.makeKeyAndOrderFront(nil)
    }

    private var card: (style: CardStyle, shape: CardShape)?
    private var sizeBeforePanel: (old: CGSize, grown: CGSize)?

    private func applyPreferences() {
        guard let window else { return }
        let defaults = UserDefaults.standard
        let level: NSWindow.Level = defaults.bool(forKey: Preference.floating) ? .floating : .normal
        if window.level != level { window.level = level }

        let new = Preference.card
        if let old = card, old != new {
            let size = window.frame.size
            if let height = PlayerLayout.towerHeight(width: size.width, height: size.height, from: old, to: new) {
                // Not from inside the change that got us here, SwiftUI is still in the middle of it.
                DispatchQueue.main.async { self.resize(to: CGSize(width: size.width, height: height)) }
            }
        }
        card = new
    }

    /// Resizes from the top left corner and stays on the screen.
    private func resize(to size: CGSize, animate: Bool = true) {
        guard let window else { return }
        var frame = window.frame
        frame.origin.y += frame.height - size.height
        frame.size = size
        if let visible = window.screen?.visibleFrame {
            frame.origin.x = max(visible.minX, min(frame.origin.x, visible.maxX - size.width))
            frame.origin.y = max(visible.minY, min(frame.origin.y, visible.maxY - size.height))
        }
        window.setFrame(frame, display: true, animate: animate && window.isVisible)
    }

    /// Lists do not fit the small forms: the window grows for them and shrinks back after.
    private func makeRoom(for panel: PlayerScreen.Panel?) {
        guard let window else { return }
        let size = window.frame.size
        if panel != nil {
            let least = PlayerLayout.panelMinimum
            guard sizeBeforePanel == nil, size.width < least.width || size.height < least.height else { return }
            let grown = CGSize(width: max(size.width, least.width), height: max(size.height, least.height))
            sizeBeforePanel = (size, grown)
            resize(to: grown)
        } else if let before = sizeBeforePanel {
            sizeBeforePanel = nil
            // Resized by hand meanwhile, so that is the size wanted.
            if size == before.grown { resize(to: before.old) }
        }
    }

    /// In the small forms the window buttons would sit on the picture, they wait for the pointer.
    private func updateButtons() {
        guard let window else { return }
        let isShown = screen.isHovered || screen.panel != nil || screen.form == .tower || screen.form == .stage
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(kind)?.animator().alphaValue = isShown ? 1 : 0
            }
        }
    }

    // MARK: Actions

    func showLibrary() {
        window?.makeKeyAndOrderFront(nil)
        withAnimation(.panel) { screen.panel = .library }
    }

    func showUpNext() {
        window?.makeKeyAndOrderFront(nil)
        withAnimation(.panel) { screen.panel = .upNext }
    }

    func openClipboard() {
        if let text = NSPasteboard.general.string(forType: .string) { open(text) }
    }

    @discardableResult
    func open(_ text: String) -> Bool {
        guard player.open(text) else { return false }
        window?.makeKeyAndOrderFront(nil)
        withAnimation(.panel) { screen.panel = nil }
        return true
    }

    private enum Swipe {
        case ignored, moving(Double), done
    }
    private var swipe = Swipe.ignored

    /// Two fingers up bring the list of what comes next, two fingers down put it away.
    private func swipe(_ event: NSEvent) -> Bool {
        if event.phase == .began {
            let listens = switch screen.panel {
            case nil: player.video != nil
            case .upNext: screen.isListAtTop
            default: false
            }
            swipe = listens && event.window === window ? .moving(0) : .ignored
        }
        switch swipe {
        case .ignored: return false
        // The rest of the gesture and its momentum would scroll the list that has just come.
        case .done: return true
        case .moving(let distance):
            guard event.momentumPhase.isEmpty, abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) else { return false }
            let up = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
            let total = distance + (screen.panel == nil ? up : -up)
            swipe = .moving(total)
            guard total > 40 else { return false }
            swipe = .done
            withAnimation(.panel) { screen.panel = screen.panel == nil ? .upNext : nil }
            return true
        }
    }

    /// Bare keys, by position, so that they work in any keyboard layout.
    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === window, !(window?.firstResponder is NSText) else { return false }
        switch (event.keyCode, event.modifierFlags.intersection([.command, .option, .control, .shift])) {
        case (49, []): player.toggle()
        case (123, []): player.skip(by: -10)
        case (124, []): player.skip(by: 10)
        case (125, []): player.volume = max(0, player.volume - 0.05)
        case (126, []): player.volume = min(1, player.volume + 0.05)
        case (53, []) where screen.panel != nil: withAnimation(.panel) { screen.panel = nil }
        case (9, .command): return open(NSPasteboard.general.string(forType: .string) ?? "")
        default: return false
        }
        return true
    }
}

/// How the player looks at the moment, shared with the window around it.
@MainActor @Observable
final class PlayerScreen {
    enum Panel { case library, tracks, upNext }

    var panel: Panel? {
        didSet {
            guard panel != oldValue else { return }
            onPanel?(panel)
            onChange?()
        }
    }
    var isHovered = false { didSet { if isHovered != oldValue { onChange?() } } }
    var form = PlayerLayout.Form.tower { didSet { if form != oldValue { onChange?() } } }

    /// Nothing above to scroll to, so a swipe down puts the list away.
    @ObservationIgnored var isListAtTop = true
    @ObservationIgnored var resize: ((CGSize) -> Void)?
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onPanel: ((Panel?) -> Void)?
}

extension Animation {
    static let panel = Animation.spring(duration: 0.38, bounce: 0.08)
}
