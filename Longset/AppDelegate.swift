import Carbon.HIToolbox
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    lazy var player = Player()
    private(set) lazy var screen = PlayerScreen()
    private(set) lazy var hotkeys = Hotkeys()
    private var window: NSWindow?
    private var isLeaving = false
    /// Keys the player has acted on and that are still down.
    private var heldKeys: Set<UInt16> = []
    private var observer: NSObjectProtocol?
    private var occlusion: NSObjectProtocol?

    override init() {
        Preference.register()
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeWindow()
        hotkeys.perform = { [weak self] in self?.perform($0) }
        player.onProblem = { [weak self] in self?.report($0, $1) }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            return self.takes(event) ? nil : event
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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isLeaving else { return .terminateLater }
        isLeaving = true
        player.saveProgress(force: true)
        window?.orderOut(nil)
        Task {
            await player.fadeOut()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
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

        occlusion = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                self.screen.isInSight = window.occlusionState.contains(.visible)
            }
        }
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

    /// What the keys and the menus do.
    func perform(_ hotkey: Hotkey) {
        let defaults = UserDefaults.standard
        let toggle = { (key: String) in defaults.set(!defaults.bool(forKey: key), forKey: key) }
        switch hotkey {
        case .playPause, .globalPlayPause: player.toggle()
        case .next, .globalNext: player.next()
        case .previous, .globalPrevious: player.previous()
        case .nextVideo: player.nextVideo()
        case .forward: player.skip(by: 10)
        case .back: player.skip(by: -10)
        case .volumeUp: player.volume = min(1, player.volume + 0.05)
        case .volumeDown: player.volume = max(0, player.volume - 0.05)
        case .favorite, .globalFavorite: player.toggleFavorite()
        case .repeats: toggle(Preference.repeats)
        case .endless: toggle(Preference.endless)
        case .find: show(.library)
        case .openLink, .globalOpenLink: if !open(clipboard) { NSSound.beep() }
        case .queueLink: if !player.enqueue(link: clipboard) { NSSound.beep() }
        case .tracklist: if player.hasTracks { show(.tracks) }
        case .upNext: if player.video != nil { show(.upNext) }
        case .video, .cover, .vinyl: defaults.set(hotkey.rawValue, forKey: Preference.style)
        case .player: screen.resize?(PlayerLayout.towerSize(style: Preference.card.style, shape: Preference.card.shape))
        case .tile: screen.resize?(PlayerLayout.tileSize)
        case .strip: screen.resize?(PlayerLayout.stripSize)
        case .keepOnTop: toggle(Preference.floating)
        case .globalShow: showOrHide()
        }
    }

    private var clipboard: String { NSPasteboard.general.string(forType: .string) ?? "" }

    private func show(_ panel: PlayerScreen.Panel) {
        window?.makeKeyAndOrderFront(nil)
        withAnimation(.panel) { screen.panel = panel }
    }

    private func showOrHide() {
        guard let window else { return }
        let isInSight = window.isVisible && !NSApp.isHidden && window.isOnActiveSpace && (NSApp.isActive || window.level == .floating)
        if isInSight { return NSApp.hide(nil) }
        // To where the user is, not the other way round.
        window.collectionBehavior.insert(.moveToActiveSpace)
        NSApp.unhide(nil)
        // The polite activate() waits for the app in front to give way, which it does not know to do.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        // The move happens once the app is active, not right away.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { window.collectionBehavior.remove(.moveToActiveSpace) }
    }

    private func report(_ title: LocalizedStringResource, _ text: LocalizedStringResource) {
        let alert = NSAlert()
        alert.messageText = String(localized: title)
        alert.informativeText = String(localized: text)
        if let window, window.isVisible { alert.beginSheetModal(for: window) } else { alert.runModal() }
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

    /// A key belongs to the player from press to release. YouTube acts on the release of Space,
    /// with the video in focus it would start again right after a pause.
    private func takes(_ event: NSEvent) -> Bool {
        if event.type == .keyUp { return heldKeys.remove(event.keyCode) != nil }
        let isTaken = handle(event)
        if isTaken { heldKeys.insert(event.keyCode) } else { heldKeys.remove(event.keyCode) }
        return isTaken
    }

    /// While text is being typed only the menus listen.
    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === window, !(window?.firstResponder is NSText) else { return false }
        let shortcut = Shortcut(event)
        if shortcut == Shortcut(kVK_Escape), screen.panel != nil {
            withAnimation(.panel) { screen.panel = nil }
        } else if shortcut == Shortcut(kVK_ANSI_V, .command) {
            return open(clipboard)
        } else if let hotkey = hotkeys.hotkey(for: shortcut) {
            if !event.isARepeat || hotkey.repeatsWhenHeld { perform(hotkey) }
        } else {
            return false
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

    /// Hidden or covered, the window has no one to move anything for.
    var isInSight = true

    /// Nothing above to scroll to, so a swipe down puts the list away.
    @ObservationIgnored var isListAtTop = true
    @ObservationIgnored var resize: ((CGSize) -> Void)?
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onPanel: ((Panel?) -> Void)?
}

extension Animation {
    static let panel = Animation.spring(duration: 0.38, bounce: 0.08)
}
