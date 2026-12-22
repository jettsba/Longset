import SwiftUI

/// The window where every key can be changed.
struct HotkeysView: View {
    static let window = "hotkeys"

    @Environment(Hotkeys.self) private var hotkeys

    var body: some View {
        VStack(spacing: 0) {
            Form {
                ForEach(Hotkey.groups) { group in
                    Section {
                        ForEach(group.hotkeys) { hotkey in
                            LabeledContent(hotkey.title) { KeyField(hotkey: hotkey) }
                        }
                    } header: {
                        Text(group.title)
                        if let note = group.note { Text(note) }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Text("Click a shortcut and press the new one.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Restore Defaults") { hotkeys.reset() }
                    .disabled(hotkeys.isStandard)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 440, height: 560)
        .background(FocusReset())
        .onDisappear { hotkeys.recording = nil }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in hotkeys.recording = nil }
    }
}

/// Shows the key and takes a new one after a click.
private struct KeyField: View {
    let hotkey: Hotkey
    @Environment(Hotkeys.self) private var hotkeys
    @State private var isHovered = false

    private var isRecording: Bool { hotkeys.recording == hotkey }

    var body: some View {
        HStack(spacing: 6) {
            if isHovered, !isRecording, hotkeys[hotkey] != nil {
                Button { hotkeys.set(nil, for: hotkey) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .help("Remove Shortcut")
                    .accessibilityLabel("Remove Shortcut")
            }
            Button { hotkeys.recording = isRecording ? nil : hotkey } label: {
                label
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .frame(minWidth: 64, minHeight: 22)
                    .background(isRecording ? Color.accentColor.opacity(0.2) : .primary.opacity(isHovered ? 0.12 : 0.07), in: .rect(cornerRadius: 6))
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: isRecording ? 1.5 : 0) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(hotkey.title))
            .accessibilityValue(hotkeys[hotkey]?.label ?? String(localized: "None"))
        }
        .onHover { isHovered = $0 }
    }

    private var label: Text {
        if isRecording { return Text("Press Keys…").foregroundStyle(.secondary) }
        if let shortcut = hotkeys[hotkey] { return Text(verbatim: shortcut.label) }
        return Text("None").foregroundStyle(.tertiary)
    }
}
