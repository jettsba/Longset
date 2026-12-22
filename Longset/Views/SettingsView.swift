import SwiftUI
import WebKit

struct SettingsView: View {
    @Environment(Player.self) private var player
    @AppStorage(Preference.style) private var style = CardStyle.video
    @AppStorage(Preference.shape) private var shape = CardShape.square
    @AppStorage(Preference.ambient) private var ambient = true
    @AppStorage(Preference.floating) private var floating = false
    @AppStorage(Preference.resume) private var resume = true
    @AppStorage(Preference.endless) private var endless = true
    @AppStorage(Preference.blocksAds) private var blocksAds = true
    @State private var account = Account()

    var body: some View {
        Form {
            Section("Card") {
                HStack(spacing: 16) {
                    ForEach(CardStyle.allCases) { option in
                        StyleTile(style: option, artwork: player.artwork, isSelected: option == style) { style = option }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                Picker("Shape", selection: $shape) {
                    ForEach(CardShape.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(style == .vinyl)
                Toggle("Background in the colors of the video", isOn: $ambient)
            }
            Section("Player") {
                Toggle("Keep on top of other windows", isOn: $floating)
                Toggle("Continue long videos where you left off", isOn: $resume)
                Toggle(isOn: $endless) {
                    Text("Endless playback")
                    Text("When a video ends, a similar one starts.")
                }
            }
            Section {
                Toggle("Block ads", isOn: $blocksAds)
                    .onChange(of: blocksAds) { player.applyAdBlocking() }
                LabeledContent(account.isSignedIn ? "Signed in" : "Not signed in") {
                    if account.isSignedIn {
                        Button("Sign Out") { Task { await account.signOut(); player.reload() } }
                    } else {
                        Button("Sign In…") { account.signIn { player.reload() } }
                    }
                }
            } header: {
                Text(verbatim: "YouTube")
            } footer: {
                Text("Signing in is optional. Some videos are not available without an account.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .background(FocusReset())
        .task { await account.refresh() }
    }
}

/// With keyboard navigation on, macOS opens a window with its first control focused.
/// Here nothing is until Tab is pressed.
private struct FocusReset: NSViewRepresentable {
    final class Probe: NSView {
        private var observers: [NSObjectProtocol] = []
        private var isFresh = true

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            isFresh = true
            observe(NSWindow.didBecomeKeyNotification, of: window) { $0.clear() }
            observe(NSWindow.willCloseNotification, of: window) { $0.isFresh = true }
            if window.isKeyWindow { clear() }
        }

        private func observe(_ name: Notification.Name, of window: NSWindow, action: @escaping @MainActor (Probe) -> Void) {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { action(self) } }
            })
        }

        private func clear() {
            guard isFresh else { return }
            isFresh = false
            // After the window has picked its first control.
            DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(nil) }
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}

private struct StyleTile: View {
    let style: CardStyle
    let artwork: Artwork?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                preview
                    .frame(width: 88, height: 88)
                    .padding(4)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(Color.accentColor, lineWidth: 3)
                            .opacity(isSelected ? 1 : 0)
                    }
                Text(style.name).fontWeight(isSelected ? .semibold : .regular)
            }
            .contentShape(Rectangle())
            .contentShape(.focusEffect, .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var preview: some View {
        switch style {
        case .video:
            picture.overlay {
                Image(systemName: "play.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.black.opacity(0.45), in: .circle)
            }
            .clipShape(.rect(cornerRadius: 10))
        case .cover:
            picture.clipShape(.rect(cornerRadius: 10))
        case .vinyl:
            Circle().fill(Color(white: 0.07))
                .overlay {
                    ForEach(1..<6) { ring in
                        Circle().strokeBorder(.white.opacity(0.1), lineWidth: 0.5).padding(Double(ring) * 4.5)
                    }
                }
                .overlay { picture.clipShape(.circle).padding(27) }
                .overlay { Circle().fill(Color(white: 0.07)).frame(width: 5) }
        }
    }

    @ViewBuilder private var picture: some View {
        if let artwork {
            Image(nsImage: artwork.square).resizable()
        } else {
            LinearGradient(colors: [.orange, .pink, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

/// The YouTube sign-in, kept in the same store the player page reads.
@MainActor @Observable
final class Account: NSObject, WKNavigationDelegate, NSWindowDelegate {
    private(set) var isSignedIn = false
    @ObservationIgnored private var window: NSWindow?
    @ObservationIgnored private var done: (() -> Void)?

    func refresh() async {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        isSignedIn = cookies.contains { $0.name == "LOGIN_INFO" && $0.domain.hasSuffix("youtube.com") }
    }

    func signIn(done: @escaping () -> Void) {
        self.done = done
        let configuration = WKWebViewConfiguration()
        // macOS keeps passkeys for browsers only. Told there are none, Google asks for something
        // that works here, like a tap on the phone, and not for a key it can never get.
        configuration.userContentController.addUserScript(WKUserScript(
            source: "delete window.PublicKeyCredential;", injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 640), configuration: configuration)
        view.customUserAgent = YouTubePage.userAgent
        view.navigationDelegate = self
        view.load(URLRequest(url: URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com%2Fsignin%3Faction_handle_signin%3Dtrue%26next%3D%252F")!))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = String(localized: "Sign in to YouTube")
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    func signOut() async {
        let store = WKWebsiteDataStore.default()
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        await refresh()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView.url?.host() == "www.youtube.com" else { return }
        Task {
            await refresh()
            guard isSignedIn else { return }
            window?.close()
            done?()
            done = nil
        }
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
    }
}
