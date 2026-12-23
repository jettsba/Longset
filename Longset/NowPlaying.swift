import AppKit
import MediaPlayer

/// The app's own entry in Control Center, with the media keys that go with it.
///
/// WebKit would publish one for the page too, nowplaying.js keeps it from doing that.
@MainActor
final class NowPlaying {
    enum Command {
        case play, pause, toggle, next, previous
        case seek(Double)
        case skip(Double)
    }

    struct Info: Equatable {
        var title: String
        var artist: String
        var album: String
        var duration: Double
        var hasTracks: Bool
    }

    private let center = MPNowPlayingInfoCenter.default()
    private let commands = MPRemoteCommandCenter.shared()
    private var artwork: MPMediaItemArtwork?
    private let perform: @MainActor (Command) -> Void
    private var isRegistered = false

    init(perform: @escaping @MainActor (Command) -> Void) {
        self.perform = perform
    }

    /// Taking commands is enough to show up in Control Center, so this waits for something
    /// to show. Otherwise the entry starts out empty and its tile may stay that way.
    private func register() {
        guard !isRegistered else { return }
        isRegistered = true
        let perform = perform
        func on(_ command: MPRemoteCommand, _ make: @escaping (MPRemoteCommandEvent) -> Command?) {
            command.isEnabled = true
            command.addTarget { event in
                guard let action = make(event) else { return .commandFailed }
                Task { @MainActor in perform(action) }
                return .success
            }
        }
        on(commands.playCommand) { _ in .play }
        on(commands.pauseCommand) { _ in .pause }
        on(commands.togglePlayPauseCommand) { _ in .toggle }
        on(commands.nextTrackCommand) { _ in .next }
        on(commands.previousTrackCommand) { _ in .previous }
        on(commands.changePlaybackPositionCommand) { event in
            (event as? MPChangePlaybackPositionCommandEvent).map { .seek($0.positionTime) }
        }
        commands.skipForwardCommand.preferredIntervals = [NSNumber(value: Player.skipForward)]
        commands.skipBackwardCommand.preferredIntervals = [NSNumber(value: Player.skipBack)]
        on(commands.skipForwardCommand) { _ in .skip(Player.skipForward) }
        on(commands.skipBackwardCommand) { _ in .skip(-Player.skipBack) }
    }

    func setArtwork(_ image: NSImage?) {
        artwork = image.map { image in
            MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image }
        }
    }

    func update(_ info: Info?, position: Double, playing: Bool) {
        guard let info else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        var entry: [String: Any] = [
            MPMediaItemPropertyTitle: info.title,
            MPMediaItemPropertyArtist: info.artist,
            MPMediaItemPropertyAlbumTitle: info.album,
            MPMediaItemPropertyPlaybackDuration: info.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        entry[MPMediaItemPropertyArtwork] = artwork
        center.nowPlayingInfo = entry
        center.playbackState = playing ? .playing : .paused

        register()
        // With no tracks to jump between, Control Center shows the skip buttons instead.
        commands.nextTrackCommand.isEnabled = info.hasTracks
        commands.previousTrackCommand.isEnabled = info.hasTracks
        commands.skipForwardCommand.isEnabled = !info.hasTracks
        commands.skipBackwardCommand.isEnabled = !info.hasTracks
    }
}
