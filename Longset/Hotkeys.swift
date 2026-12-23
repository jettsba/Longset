import AppKit
import Carbon.HIToolbox
import Observation
import SwiftUI

/// Everything a key can be assigned to.
enum Hotkey: String, CaseIterable, Identifiable {
    case playPause, next, previous, nextVideo, forward, back, volumeUp, volumeDown, favorite, repeats, endless
    case find, openLink, queueLink, tracklist, upNext
    case video, cover, vinyl, player, tile, strip, keepOnTop
    case globalShow, globalPlayPause, globalNext, globalPrevious, globalFavorite, globalOpenLink

    var id: Self { self }

    struct Group: Identifiable {
        let id: String
        let title: LocalizedStringKey
        var note: LocalizedStringKey?
        let hotkeys: [Hotkey]
    }

    static let groups = [
        Group(id: "global", title: "In Any App", note: "Work even when Longset is in the background.",
              hotkeys: [.globalShow, .globalPlayPause, .globalNext, .globalPrevious, .globalFavorite, .globalOpenLink]),
        Group(id: "playback", title: "Playback",
              hotkeys: [.playPause, .next, .previous, .nextVideo, .forward, .back, .volumeUp, .volumeDown, .favorite, .repeats, .endless]),
        Group(id: "navigation", title: "Navigation", hotkeys: [.find, .openLink, .queueLink, .tracklist, .upNext]),
        Group(id: "view", title: "View", hotkeys: [.video, .cover, .vinyl, .player, .tile, .strip, .keepOnTop]),
    ]

    /// Held down, the rest act once.
    var repeatsWhenHeld: Bool { [.forward, .back, .volumeUp, .volumeDown].contains(self) }

    var isGlobal: Bool { rawValue.hasPrefix("global") }

    var title: LocalizedStringKey {
        switch self {
        case .playPause, .globalPlayPause: "Play or Pause"
        case .next, .globalNext: "Next"
        case .previous, .globalPrevious: "Previous"
        case .nextVideo: "Next Video"
        case .forward: "Forward 10 Seconds"
        case .back: "Back 10 Seconds"
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .favorite, .globalFavorite: "Add to Favorites"
        case .repeats: "Repeat"
        case .endless: "Endless Playback"
        case .find: "Find a Mix"
        case .openLink, .globalOpenLink: "Open Link from Clipboard"
        case .queueLink: "Add Link from Clipboard to Queue"
        case .tracklist: "Tracklist"
        case .upNext: "Up Next"
        case .video: "Video"
        case .cover: "Cover"
        case .vinyl: "Vinyl"
        case .player: "Player"
        case .tile: "Tile"
        case .strip: "Strip"
        case .keepOnTop: "Keep on Top"
        case .globalShow: "Show or Hide Longset"
        }
    }

    /// Nothing works in other apps until asked for.
    var standard: Shortcut? {
        switch self {
        case .playPause: Shortcut(kVK_Space)
        case .next: Shortcut(kVK_RightArrow, .command)
        case .previous: Shortcut(kVK_LeftArrow, .command)
        case .nextVideo: Shortcut(kVK_RightArrow, [.command, .option])
        case .forward: Shortcut(kVK_RightArrow)
        case .back: Shortcut(kVK_LeftArrow)
        case .volumeUp: Shortcut(kVK_UpArrow)
        case .volumeDown: Shortcut(kVK_DownArrow)
        case .favorite: Shortcut(kVK_ANSI_L, .command)
        case .repeats: Shortcut(kVK_ANSI_R, .command)
        case .find: Shortcut(kVK_ANSI_F, .command)
        case .openLink: Shortcut(kVK_ANSI_V, [.command, .shift])
        case .queueLink: Shortcut(kVK_ANSI_V, [.command, .option])
        case .upNext: Shortcut(kVK_ANSI_U, [.command, .option])
        case .video: Shortcut(kVK_ANSI_1, .command)
        case .cover: Shortcut(kVK_ANSI_2, .command)
        case .vinyl: Shortcut(kVK_ANSI_3, .command)
        case .player: Shortcut(kVK_ANSI_1, [.command, .option])
        case .tile: Shortcut(kVK_ANSI_2, [.command, .option])
        case .strip: Shortcut(kVK_ANSI_3, [.command, .option])
        case .keepOnTop: Shortcut(kVK_ANSI_T, .command)
        case .endless, .tracklist, .globalShow, .globalPlayPause, .globalNext, .globalPrevious, .globalFavorite, .globalOpenLink: nil
        }
    }
}

extension CardStyle {
    var hotkey: Hotkey {
        switch self {
        case .video: .video
        case .cover: .cover
        case .vinyl: .vinyl
        }
    }
}

/// A key by its position, so that it works in any keyboard layout, and what is held with it.
struct Shortcut: Hashable {
    let key: Int
    let modifiers: NSEvent.ModifierFlags

    static let relevant: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    init(_ key: Int, _ modifiers: NSEvent.ModifierFlags = []) {
        self.key = key
        self.modifiers = modifiers.intersection(Self.relevant)
    }

    init(_ event: NSEvent) { self.init(Int(event.keyCode), event.modifierFlags) }

    func hash(into hasher: inout Hasher) {
        hasher.combine(key)
        hasher.combine(modifiers.rawValue)
    }

    /// Held with Command or Control it cannot be mistaken for typing.
    var isCommand: Bool { !modifiers.isDisjoint(with: [.command, .control]) }
    var isFunctionKey: Bool { Self.functionKeys.contains(key) }

    /// Belong to the system or to editing text.
    var isReserved: Bool {
        if [kVK_Escape, kVK_Tab].contains(key) { return true }
        let letters = [kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_H, kVK_ANSI_M, kVK_ANSI_Comma, kVK_ANSI_X, kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_A, kVK_ANSI_Z]
        return modifiers == .command && letters.contains(key)
    }

    // MARK: On screen

    var label: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + keyLabel
    }

    private var keyLabel: String {
        if key == kVK_Space { return String(localized: "Space") }
        if let symbol = Self.symbols[key] { return symbol }
        if let index = Self.functionKeys.firstIndex(of: key) { return "F\(index + 1)" }
        return character?.uppercased() ?? "?"
    }

    /// For the menu, which shows it next to the command.
    var menu: KeyboardShortcut? {
        // Bare keys would act while text is being typed.
        guard isCommand else { return nil }
        let equivalents: [Int: KeyEquivalent] = [
            kVK_Space: .space, kVK_LeftArrow: .leftArrow, kVK_RightArrow: .rightArrow, kVK_UpArrow: .upArrow, kVK_DownArrow: .downArrow,
            kVK_Return: .return, kVK_Delete: .delete, kVK_ForwardDelete: .deleteForward, kVK_Home: .home, kVK_End: .end,
            kVK_PageUp: .pageUp, kVK_PageDown: .pageDown,
        ]
        guard let equivalent = equivalents[key] ?? character?.first.map({ KeyEquivalent($0) }) else { return nil }
        var held: SwiftUI.EventModifiers = []
        if modifiers.contains(.command) { held.insert(.command) }
        if modifiers.contains(.option) { held.insert(.option) }
        if modifiers.contains(.control) { held.insert(.control) }
        if modifiers.contains(.shift) { held.insert(.shift) }
        return KeyboardShortcut(equivalent, modifiers: held)
    }

    /// The Latin letter on the key.
    private var character: String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(key), UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).lowercased()
        return text.trimmingCharacters(in: .controlCharacters.union(.whitespaces)).isEmpty ? nil : text
    }

    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
    private static let symbols = [
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤",
        kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]
}

/// The assigned keys. Those for other apps are registered with the system, which needs no permission.
@MainActor @Observable
final class Hotkeys {
    /// Only what differs from the standard, an empty list is no key at all.
    private var custom: [String: [Int]] {
        didSet {
            UserDefaults.standard.set(custom, forKey: Preference.hotkeys)
            register()
        }
    }
    /// Waits for its new key. Until then keys go here and not to their actions.
    var recording: Hotkey? {
        didSet {
            guard (recording == nil) != (oldValue == nil) else { return }
            register()
            watch()
        }
    }
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored var perform: ((Hotkey) -> Void)?
    @ObservationIgnored private var registered: [EventHotKeyRef] = []
    @ObservationIgnored private var handler: EventHandlerRef?

    init() {
        custom = UserDefaults.standard.dictionary(forKey: Preference.hotkeys) as? [String: [Int]] ?? [:]
        listen()
        register()
    }

    subscript(hotkey: Hotkey) -> Shortcut? {
        guard let saved = custom[hotkey.rawValue] else { return hotkey.standard }
        return saved.count == 2 ? Shortcut(saved[0], .init(rawValue: UInt(saved[1]))) : nil
    }

    var isStandard: Bool { custom.isEmpty }

    /// A key does one thing: whatever had this one before is left without.
    func set(_ shortcut: Shortcut?, for hotkey: Hotkey) {
        var new = custom
        if let shortcut {
            for other in Hotkey.allCases where other != hotkey && self[other] == shortcut { new[other.rawValue] = [] }
        }
        new[hotkey.rawValue] = shortcut.map { [$0.key, Int($0.modifiers.rawValue)] } ?? []
        for hotkey in Hotkey.allCases where hotkey.standard == nil && new[hotkey.rawValue] == [] { new[hotkey.rawValue] = nil }
        if shortcut == hotkey.standard { new[hotkey.rawValue] = nil }
        custom = new
    }

    func reset() { custom = [:] }

    /// The action inside the app for this key.
    func hotkey(for shortcut: Shortcut) -> Hotkey? {
        Hotkey.allCases.first { !$0.isGlobal && self[$0] == shortcut }
    }

    // MARK: Recording

    private func watch() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard recording != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseUp]) { [weak self] event in
            guard let self, let hotkey = self.recording else { return event }
            guard event.type == .keyDown else {
                // A click on a field has its say first, on anything else it ends the recording.
                DispatchQueue.main.async { if self.recording == hotkey { self.recording = nil } }
                return event
            }
            self.take(Shortcut(event), for: hotkey)
            return nil
        }
    }

    private func take(_ shortcut: Shortcut, for hotkey: Hotkey) {
        if shortcut == Shortcut(kVK_Escape) {
            recording = nil
            return
        }
        // A bare letter in every app would make typing it impossible.
        let suits = !hotkey.isGlobal || shortcut.isCommand || shortcut.modifiers.contains(.option) || shortcut.isFunctionKey
        guard suits, !shortcut.isReserved else { return NSSound.beep() }
        set(shortcut, for: hotkey)
        recording = nil
    }

    // MARK: Other apps

    private static let signature: OSType = 0x4C6E_6773 // Lngs

    private func listen() {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, context in
            var id = EventHotKeyID()
            guard let context, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                                 MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == Hotkeys.signature else { return OSStatus(eventNotHandledErr) }
            let hotkeys = Unmanaged<Hotkeys>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { hotkeys.perform?(Hotkey.allCases[Int(id.id)]) }
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    private func register() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        guard recording == nil else { return }
        for (index, hotkey) in Hotkey.allCases.enumerated() where hotkey.isGlobal {
            guard let shortcut = self[hotkey] else { continue }
            var held = 0
            if shortcut.modifiers.contains(.command) { held |= cmdKey }
            if shortcut.modifiers.contains(.option) { held |= optionKey }
            if shortcut.modifiers.contains(.control) { held |= controlKey }
            if shortcut.modifiers.contains(.shift) { held |= shiftKey }
            var reference: EventHotKeyRef?
            RegisterEventHotKey(UInt32(shortcut.key), UInt32(held), EventHotKeyID(signature: Self.signature, id: UInt32(index)),
                                GetEventDispatcherTarget(), 0, &reference)
            if let reference { registered.append(reference) }
        }
    }
}
