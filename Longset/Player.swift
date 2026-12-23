import AppKit
import Observation

@MainActor @Observable
final class Player {
    enum Status: Equatable {
        case idle, loading, playing, paused, failed(String)
    }

    enum SleepTimer: Equatable {
        case at(Date)
        case endOfTrack(Double)
    }

    nonisolated static let skipForward = 30.0
    nonisolated static let skipBack = 15.0

    private(set) var video: Video?
    private(set) var artwork: Artwork?
    private(set) var status = Status.idle {
        didSet { if status != oldValue { keepAwake() } }
    }
    private(set) var time = 0.0
    /// Where the timeline or the record is being dragged to, until it is let go.
    var scrubTime: Double?
    private(set) var isAd = false
    private(set) var isLive = false
    private(set) var isStalled = false
    /// The page has shown at least one frame of this video.
    private(set) var hasPicture = false
    private(set) var sleepTimer: SleepTimer?
    /// Similar videos, the first one goes on after this. Nil until YouTube has answered.
    private(set) var upNext: [Video]?
    /// Picked by hand or from a playlist. Similar videos wait until it is over.
    private(set) var queue: [Video] = [] {
        didSet { if queue != oldValue { queueShelf.write(queue) } }
    }

    /// The card is stretched past what 720p fills.
    @ObservationIgnored var showsLargePicture = false {
        didSet { if showsLargePicture != oldValue { applyQuality() } }
    }

    var volume: Double {
        didSet {
            UserDefaults.standard.set(volume, forKey: Preference.volume)
            page.setVolume(volume)
        }
    }

    let library = Library()
    let favorites = Favorites()
    let hidden = Hidden()
    let forYou = ForYou()
    @ObservationIgnored let page = YouTubePage()
    @ObservationIgnored private var nowPlaying: NowPlaying!
    @ObservationIgnored private var published: (info: NowPlaying.Info, playing: Bool, position: Double, at: Date)?
    @ObservationIgnored private var loadedID: String?
    @ObservationIgnored private var configured = false
    /// The page has told what it is playing, so an ad can be told from the video by its length.
    @ObservationIgnored private var detailed = false
    @ObservationIgnored private var hasVolume = false
    @ObservationIgnored private var seekingUntil = Date.distantPast
    @ObservationIgnored private var commandedAt = Date.distantPast
    @ObservationIgnored private var savedAt = Date.distantPast
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    @ObservationIgnored private var relatedTask: Task<Void, Never>?
    @ObservationIgnored private var related: [Video] = []
    /// To try instead when the video that went on by itself does not play, after the queue.
    @ObservationIgnored private var spares: [Video] = []
    @ObservationIgnored private var wentOnByItself = false
    @ObservationIgnored private let queueShelf = Shelf("queue")
    @ObservationIgnored private var linkTask: Task<Void, Never>?
    /// For what went wrong away from the player: a title and an explanation.
    @ObservationIgnored var onProblem: ((LocalizedStringResource, LocalizedStringResource) -> Void)?

    init() {
        volume = UserDefaults.standard.double(forKey: Preference.volume)
        queue = queueShelf.read() ?? []
        nowPlaying = NowPlaying { [weak self] in self?.perform($0) }
        page.onEvent = { [weak self] in self?.handle($0) }
        // The last video waits on the player, the page itself loads on the first play.
        if let last = library.videos.first {
            show(last)
            time = last.resumePoint
            status = .paused
        }
    }

    // MARK: Reading

    var duration: Double { video?.duration ?? 0 }
    var chapters: [Chapter] { video?.chapters ?? [] }
    var isPlaying: Bool { status == .playing || status == .loading }
    var isBusy: Bool { status == .loading || (status == .playing && isStalled) }
    var hasTracks: Bool { !chapters.isEmpty }

    var chapterIndex: Int? { chapters.lastIndex { $0.start <= time + 0.5 } }
    var chapter: Chapter? { chapterIndex.map { chapters[$0] } }

    func chapter(at time: Double) -> Chapter? { chapters.last { $0.start <= time } }

    // MARK: Playing

    /// Opens a link to a video or a playlist. Returns false when the text is neither.
    @discardableResult
    func open(_ text: String) -> Bool {
        let link = VideoLink(text), playlist = PlaylistLink(text)
        guard link != nil || playlist != nil else { return false }
        linkTask?.cancel()
        if let link { start(library[link.id] ?? Video(id: link.id, title: "", channel: ""), at: link.time) }
        guard let playlist else { return true }
        linkTask = Task { [weak self] in
            let videos = try? await Catalog.playlist(playlist.id)
            guard let self, !Task.isCancelled else { return }
            if let link {
                guard let videos, self.video?.id == link.id else { return }
                self.enqueue(Self.rest(of: videos, after: link.id), first: true)
            } else if let videos {
                self.start(videos[0])
                self.wentOnByItself = true
                self.enqueue(Array(videos.dropFirst()), first: true)
            } else {
                self.onProblem?("Playlist Unavailable", "It may be private or deleted. Check your internet connection too.")
            }
        }
        return true
    }

    /// The part of a playlist that comes after this video.
    private static func rest(of videos: [Video], after id: String) -> [Video] {
        videos.firstIndex { $0.id == id }.map { Array(videos[($0 + 1)...]) } ?? videos
    }

    func start(_ video: Video, at time: Double? = nil) {
        saveProgress(force: true)
        spares = []
        wentOnByItself = false
        queue.removeAll { $0.id == video.id }
        let known = library[video.id] ?? video
        show(known)
        let resumes = UserDefaults.standard.bool(forKey: Preference.resume)
        load(at: time ?? (resumes ? known.resumePoint : 0))
    }

    func toggle() { isPlaying ? pause() : play() }

    func play() {
        guard let video else { return }
        if loadedID != video.id || isFailed { return load(at: time) }
        status = .playing
        commandedAt = .now
        page.play()
        publish()
    }

    func pause() {
        guard isPlaying else { return }
        status = .paused
        commandedAt = .now
        page.pause()
        saveProgress(force: true)
        publish()
    }

    /// The sound lives in a process of its own. Left alone with a playing video it crackles for up to a second
    /// after the app is gone, so it has to let go of the speakers first. Never waits for the page, it may be stuck.
    func fadeOut() async {
        guard loadedID != nil, status != .paused else { return }
        let steps = 40
        for step in (0..<steps).reversed() {
            // Small steps, bigger ones are heard as clicks.
            page.fade(to: pow(Double(step) / Double(steps), 2))
            try? await Task.sleep(for: .milliseconds(6))
        }
        page.pause()
        try? await Task.sleep(for: .milliseconds(100))
        page.unload()
        try? await Task.sleep(for: .milliseconds(400))
    }

    func seek(to target: Double) {
        guard video != nil, !isAd else { return }
        let target = min(max(target, 0), max(duration - 1, 0))
        time = target
        // Reports sent before the page caught up would make the bar jump back.
        seekingUntil = .now.addingTimeInterval(1.2)
        if loadedID != nil { page.seek(to: target) }
        publish()
    }

    /// Lets go of the timeline or the record.
    func endScrub() {
        guard let target = scrubTime else { return }
        scrubTime = nil
        seek(to: target)
    }

    func skip(by seconds: Double) { seek(to: time + seconds) }

    func next() {
        guard hasTracks else { return skip(by: Self.skipForward) }
        let upcoming = chapters.first { $0.start > time + 0.5 }
        if let upcoming { seek(to: upcoming.start) } else { nextVideo() }
    }

    /// Back to the start of the track, or to the one before when already there.
    func previous() {
        guard hasTracks else { return skip(by: -Self.skipBack) }
        guard let index = chapterIndex else { return seek(to: 0) }
        let restarts = time - chapters[index].start > 4 || index == 0
        seek(to: chapters[restarts ? index : index - 1].start)
    }

    // MARK: Queue

    /// Puts the videos at the end of the queue, or ahead of everything in it.
    func enqueue(_ videos: [Video], first: Bool = false) {
        let new = videos.filter { $0.id != video?.id }
        let ids = Set(new.map(\.id))
        let rest = queue.filter { !ids.contains($0.id) }
        queue = first ? new + rest : rest + new
    }

    func dequeue(_ video: Video) { queue.removeAll { $0.id == video.id } }
    func clearQueue() { queue = [] }
    func isQueued(_ video: Video) -> Bool { queue.contains { $0.id == video.id } }

    /// Queues what the link leads to. Returns false when the text is not a link.
    func enqueue(link text: String) -> Bool {
        let link = VideoLink(text), playlist = PlaylistLink(text)
        guard link != nil || playlist != nil else { return false }
        guard video != nil else { return open(text) }
        Task { [weak self] in
            if let playlist, let videos = try? await Catalog.playlist(playlist.id) {
                self?.enqueue(link.map { link in videos.filter { $0.id == link.id } + Self.rest(of: videos, after: link.id) } ?? videos)
            } else if let link, let video = try? await Catalog.about(link.id) {
                self?.enqueue([video])
            } else {
                self?.onProblem?("Link Unavailable", "It may be private or deleted. Check your internet connection too.")
            }
        }
        return true
    }

    /// What goes on after this video, if anything does.
    var following: Video? { queue.first ?? (isEndless ? upNext?.first : nil) }

    /// Leaves this video for the next one.
    func nextVideo() {
        guard let next = following else { return }
        let similar = isEndless ? (upNext ?? []).filter { $0.id != next.id }.prefix(2) : []
        start(next, at: queue.isEmpty ? 0 : nil)
        spares = Array(similar)
        wentOnByItself = true
    }

    var isFavorite: Bool { video.map(favorites.contains) ?? false }

    func toggleFavorite() {
        // Without a name it would be a blank line on the list.
        if let video, !video.title.isEmpty { favorites.toggle(video) }
    }

    // MARK: Suggestions

    func toggleHidden(_ video: Video) {
        hidden.toggle(video)
        if upNext != nil { pickNext() }
    }

    func toggleHidden(channel: String) {
        hidden.toggle(channel: channel)
        if upNext != nil { pickNext() }
    }

    // MARK: Sleep timer

    func sleep(after minutes: Int) { arm(.at(.now.addingTimeInterval(Double(minutes) * 60))) }

    func sleepAfterTrack() {
        arm(.endOfTrack(chapters.first { $0.start > time }?.start ?? duration))
    }

    func cancelSleep() {
        sleepTask?.cancel()
        sleepTimer = nil
    }

    private func arm(_ timer: SleepTimer) {
        cancelSleep()
        sleepTimer = timer
        sleepTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.5))
                guard let self, !Task.isCancelled else { return }
                let left = switch timer {
                case .at(let date): date.timeIntervalSinceNow
                case .endOfTrack(let end): end - self.time
                }
                if left <= 0 {
                    self.pause()
                    self.sleepTimer = nil
                    // The page takes a moment to pause, no need to hear it get loud again.
                    try? await Task.sleep(for: .seconds(1))
                    self.page.setVolume(self.volume)
                    return
                }
                if left < 10 { self.page.setVolume(self.volume * left / 10) }
            }
        }
    }

    // MARK: Loading

    private var isFailed: Bool { if case .failed = status { true } else { false } }

    private func show(_ video: Video) {
        let isNew = self.video?.id != video.id
        if isNew { artwork = nil }
        self.video = video
        if isNew { findRelated() }
        time = 0
        scrubTime = nil
        isAd = false
        isLive = false
        isStalled = false
        hasPicture = false
        if case .endOfTrack = sleepTimer { cancelSleep() }
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            let artwork = await Artwork.load(for: video)
            guard let self, !Task.isCancelled else { return }
            self.artwork = artwork
            self.nowPlaying.setArtwork(artwork?.square)
            self.publish(force: true)
        }
    }

    private func findRelated() {
        guard let id = video?.id else { return }
        related = []
        upNext = nil
        relatedTask?.cancel()
        relatedTask = Task { [weak self] in
            while !Task.isCancelled {
                if let found = try? await Catalog.related(to: id) {
                    guard let self, !Task.isCancelled else { return }
                    self.related = found
                    self.pickNext()
                    return
                }
                // Offline, perhaps. The mix is long, there is time.
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private func pickNext() {
        guard let video else { return }
        upNext = Suggestions.upNext(after: video, from: related.filter { !hidden.covers($0) }, history: library.videos)
    }

    private func load(at time: Double) {
        guard let video else { return }
        loadedID = video.id
        self.time = time
        configured = false
        detailed = false
        hasVolume = false
        hasPicture = false
        status = .loading
        commandedAt = .now
        library.add(video)
        page.load(video.id, at: time)
        publish()
    }

    // MARK: Page events

    private func handle(_ event: YouTubePage.Event) {
        guard let video, loadedID == video.id else { return }
        switch event {
        case .state(let state): update(state, for: video)
        case .details(let details) where details.id == video.id: update(details)
        case .details: break
        case .ended(let id) where id == video.id: finish()
        case .ended: break
        case .unavailable where wentOnByItself && !(queue.isEmpty && spares.isEmpty):
            library.remove(video)
            var rest = spares
            start(queue.first ?? rest.removeFirst())
            spares = rest
            wentOnByItself = true
        case .failed(let reason), .unavailable(let reason):
            status = .failed(reason)
            publish()
        }
    }

    private func update(_ state: YouTubePage.State, for video: Video) {
        guard state.id.isEmpty || state.id == video.id else {
            // Before this video has played, that is the page being left still talking.
            // After, YouTube moved on to a video of its own choice.
            if configured {
                loadedID = nil
                finish()
            }
            return
        }
        if isAd != state.ad { isAd = state.ad }
        // Before anything is heard, ads included.
        if !hasVolume {
            hasVolume = true
            page.setVolume(volume)
        }

        // For a moment an ad runs without being marked as one.
        let isContent = !state.ad && detailed && (isLive || abs(state.duration - video.duration) < 5)

        if isContent, !configured, !state.paused, status != .paused, state.time > 0 {
            configured = true
            applyQuality()
        }
        let running = !state.paused
        // YouTube may load a video and never start it, above all while the window is out of sight.
        if status == .loading, state.paused, Date.now.timeIntervalSince(commandedAt) > 2 {
            commandedAt = .now
            page.play()
        }
        // The page needs a moment to act on a command, its reports until then are old news.
        if Date.now.timeIntervalSince(commandedAt) > 1 {
            if running, status == .paused, !configured {
                // Paused before the page was even ready to play.
                page.pause()
            } else if running, status != .playing, !isFailed {
                status = .playing
            } else if !running, status == .playing, !state.ad {
                status = .paused
                saveProgress(force: true)
            }
        }
        if isStalled != state.stalled { isStalled = state.stalled }

        if isContent {
            if !hasPicture, running, state.time > 0 { hasPicture = true }
            if configured, Date.now > seekingUntil || abs(state.time - time) < 2 { time = state.time }
            saveProgress()
        }
        publish()
    }

    private func update(_ details: YouTubePage.Details) {
        guard var video else { return }
        video.title = details.title
        video.channel = details.channel
        if details.duration > 0 { video.duration = details.duration }
        let listed = Tracklist.parse(details.description, duration: details.duration)
        video.chapters = listed.isEmpty ? (details.chapters.count >= 3 ? details.chapters : []) : listed
        isLive = details.live
        detailed = true
        self.video = video
        library.update(video)
        // The length may not have been known before.
        if upNext != nil { pickNext() }
        publish()
    }

    private var isEndless: Bool { UserDefaults.standard.bool(forKey: Preference.endless) }

    private func finish() {
        if case .endOfTrack = sleepTimer {
            cancelSleep()
            return stop()
        }
        if UserDefaults.standard.bool(forKey: Preference.repeats) {
            if loadedID == nil { return load(at: 0) }
            time = 0
            page.seek(to: 0)
            page.play()
            return
        }
        guard following != nil else { return stop() }
        markFinished()
        nextVideo()
    }

    private func markFinished() {
        configured = false
        video?.position = 0
        video?.finished = true
        if let video { library.update(video) }
    }

    private func stop() {
        markFinished()
        status = .paused
        time = 0
        loadedID = nil
        hasPicture = false
        // Leaves YouTube no page to start its next video from.
        page.unload()
        publish()
    }

    /// Behind a cover or a record nobody sees the picture. The sound is the same at any quality.
    func applyQuality() {
        let style = UserDefaults.standard.string(forKey: Preference.style).flatMap(CardStyle.init)
        page.setCovered(style != .video)
        page.setQuality(style != .video ? "tiny" : showsLargePicture ? "hd1080" : "hd720")
    }

    func applyAdBlocking() {
        page.addScripts()
        reload()
    }

    /// When paused, only with the next play.
    private func reload() {
        guard loadedID != nil else { return }
        if isPlaying { return load(at: time) }
        saveProgress(force: true)
        loadedID = nil
        hasPicture = false
        isAd = false
        page.unload()
    }

    func saveProgress(force: Bool = false) {
        guard var video, configured, !isAd, force || Date.now.timeIntervalSince(savedAt) > 10 else { return }
        savedAt = .now
        video.position = time
        self.video = video
        library.update(video)
    }

    /// Out of sight the app would be put to App Nap in the middle of a mix.
    private func keepAwake() {
        if isPlaying, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Playing")
        } else if !isPlaying, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }

    // MARK: Control Center

    private func perform(_ command: NowPlaying.Command) {
        switch command {
        case .play: play()
        case .pause: pause()
        case .toggle: toggle()
        case .next: next()
        case .previous: previous()
        case .seek(let time): seek(to: time)
        case .skip(let seconds): skip(by: seconds)
        }
    }

    private func publish(force: Bool = false) {
        guard let video, !video.title.isEmpty else { return }
        let track = chapter
        let info = NowPlaying.Info(title: track?.title ?? video.title, artist: video.channel,
                                   album: track == nil ? "" : video.title, duration: video.duration, hasTracks: hasTracks)
        let playing = status == .playing && !isAd && !isStalled
        // The system counts the time itself, it only needs to hear about changes.
        if !force, let last = published, last.info == info, last.playing == playing {
            let expected = last.position + (playing ? Date.now.timeIntervalSince(last.at) : 0)
            if abs(expected - time) < 1.5 { return }
        }
        published = (info, playing, time, .now)
        nowPlaying.update(info, position: time, playing: playing)
    }
}
