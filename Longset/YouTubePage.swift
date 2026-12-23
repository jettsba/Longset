import AppKit
import WebKit

/// The YouTube page the sound and the picture come from.
@MainActor
final class YouTubePage: NSObject {
    struct State {
        var id: String
        var ad: Bool
        var time: Double
        var duration: Double
        var paused: Bool
        var stalled: Bool
    }

    struct Details {
        var id: String
        var title: String
        var channel: String
        var duration: Double
        var live: Bool
        var description: String
        var chapters: [Chapter]
    }

    enum Event {
        case state(State)
        case details(Details)
        case ended(id: String)
        case failed(String)
        /// YouTube refuses to play this one.
        case unavailable(String)
    }

    // Safari's own. Without "Version/x Safari/x" YouTube serves a cut-down page.
    nonisolated static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    let view: WKWebView
    var onEvent: ((Event) -> Void)?
    private var isHushed = false
    private var hushedAt = Date.distantPast

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsAirPlayForMediaPlayback = true
        view = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: configuration)
        super.init()

        view.customUserAgent = Self.userAgent
        view.navigationDelegate = self
        view.uiDelegate = self
        view.underPageBackgroundColor = .black
        view.isInspectable = true
        // Links are dropped on the window, the page must not swallow them.
        view.unregisterDraggedTypes()

        let controller = configuration.userContentController
        controller.add(WeakHandler(self), name: "bridge")
        addScripts()

        if ProcessInfo.processInfo.environment["LONGSET_SILENT"] != nil { silence() }
    }

    /// From the next load on the page runs with or without the ad blocker, as the settings say.
    func addScripts() {
        let controller = view.configuration.userContentController
        controller.removeAllUserScripts()
        let blocksAds = UserDefaults.standard.bool(forKey: Preference.blocksAds)
        for source in (blocksAds ? [Self.adBlocker] : []) + [Self.nowPlaying, Self.bridge] {
            controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
    }

    func load(_ id: String, at time: Double) {
        var parts = URLComponents(string: "https://www.youtube.com/watch")!
        parts.queryItems = [URLQueryItem(name: "v", value: id)]
        if time >= 1 { parts.queryItems?.append(URLQueryItem(name: "t", value: "\(Int(time))s")) }
        let request = URLRequest(url: parts.url!)
        isHushed = false
        Task {
            await declineCookies()
            view.load(request)
        }
    }

    func unload() {
        view.stopLoading()
        view.loadHTMLString("<body style='background:#000'>", baseURL: nil)
    }

    func play() { run("play()") }
    func pause() { run("pause()") }

    /// See nowplaying.js. The sound starts and stops on its own too, so this follows what the
    /// page reports. Repeated, because YouTube may touch its video again at any time.
    private func hush(_ state: State) {
        let isPlaying = !state.paused
        guard isPlaying != isHushed || (isPlaying && Date.now.timeIntervalSince(hushedAt) > 2) else { return }
        isHushed = isPlaying
        hushedAt = .now
        view.evaluateJavaScript("window.longsetHush?.(\(isPlaying)); 0")
    }
    func seek(to time: Double) { run("seek(\(time))") }
    func setVolume(_ volume: Double) { run("volume(\(Int((volume * 100).rounded())))") }
    func fade(to level: Double) { run("fade(\(level))") }
    /// The card shows a cover or a record over the page. See nowplaying.js.
    func setCovered(_ covered: Bool) { view.evaluateJavaScript("window.longsetCover?.(\(covered)); 0") }
    func setQuality(_ level: String) { run("quality('\(level)')") }

    private func run(_ call: String) {
        view.evaluateJavaScript("window.longset?.\(call); 0")
    }

    /// Answers the European cookie page with "Reject all" so it never gets in the way.
    private func declineCookies() async {
        let store = view.configuration.websiteDataStore.httpCookieStore
        guard await !store.allCookies().contains(where: { $0.name == "SOCS" }),
              let cookie = HTTPCookie(properties: [
                .domain: ".youtube.com", .path: "/", .name: "SOCS", .value: "CAI", .secure: true,
                .expires: Date.now.addingTimeInterval(365 * 86400),
              ]) else { return }
        await store.setCookie(cookie)
    }

    /// Development only: mutes the page without YouTube noticing. WebKit suspends
    /// a silent page a few seconds after its window goes out of sight.
    private func silence() {
        let selector = NSSelectorFromString("_setPageMuted:")
        guard view.responds(to: selector) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, UInt) -> Void
        unsafeBitCast(view.method(for: selector), to: Setter.self)(view, selector, 1)
    }

    private static let bridge = read("bridge", "js").replacingOccurrences(of: "/*CSS*/", with: read("bridge", "css"))
    private static let adBlocker = read("adblock", "js")
    private static let nowPlaying = read("nowplaying", "js")

    private static func read(_ name: String, _ type: String) -> String {
        Bundle.main.url(forResource: name, withExtension: type).flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}

extension YouTubePage: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any] else { return }
        let text = { (key: String) in body[key] as? String ?? "" }
        let number = { (key: String) in (body[key] as? NSNumber)?.doubleValue ?? 0 }
        let flag = { (key: String) in (body[key] as? NSNumber)?.boolValue ?? false }

        switch text("type") {
        case "state":
            let state = State(id: text("id"), ad: flag("ad"), time: number("time"), duration: number("duration"),
                              paused: flag("paused"), stalled: flag("stalled"))
            hush(state)
            onEvent?(.state(state))
        case "details":
            let chapters = (body["chapters"] as? [[String: Any]] ?? []).compactMap { item -> Chapter? in
                guard let title = item["title"] as? String, let start = item["start"] as? NSNumber else { return nil }
                return Chapter(title: title, start: start.doubleValue)
            }
            onEvent?(.details(Details(id: text("id"), title: text("title"), channel: text("channel"),
                                      duration: number("duration"), live: flag("live"),
                                      description: text("description"), chapters: chapters)))
        case "ended":
            onEvent?(.ended(id: text("id")))
        case "error":
            onEvent?(.unavailable(text("reason")))
        default:
            break
        }
    }
}

extension YouTubePage: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as? URLError)?.code == .cancelled { return }
        onEvent?(.failed(error.localizedDescription))
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // Links in ads open in the browser.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, url.scheme == "https" { NSWorkspace.shared.open(url) }
        return nil
    }
}

/// The content controller keeps its handlers alive, this one it may keep.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    private weak var target: YouTubePage?
    init(_ target: YouTubePage) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
