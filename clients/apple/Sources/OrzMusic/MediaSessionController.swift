import Foundation
import OrzMusicCore

#if canImport(MediaPlayer)
import MediaPlayer
#endif

/// 锁屏 / 控制中心 / 耳机线控 / CarPlay 的媒体会话。
///
/// 只做「把系统事件转给 AppModel」和「把当前曲目写给系统」：
/// 播放器仍然由 `OrzAudioPlayer` 拥有，队列仍然在 `OrzMusicCore`。
@MainActor
final class MediaSessionController {
    var onPlay: (() -> Void)?
    var onPause: (() -> Void)?
    var onNext: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onSeek: ((Double) -> Void)?
    var onSkip: ((Double) -> Void)?

    private var configured = false
    private var lastSongID: String?
    private var lastSecond: Int = -1
    private var lastPlaying: Bool?

    func configure() {
        #if canImport(MediaPlayer)
        guard !configured else { return }
        configured = true

        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPlay?() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPause?() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPlay?() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onNext?() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onPrevious?() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in self?.onSeek?(event.positionTime) }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onSkip?(15) }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onSkip?(-15) }
            return .success
        }
        #endif
    }

    /// 进度每 0.4s 调一次，但只在「秒」变化或元数据变化时写系统，避免无谓刷新。
    func update(song: Song?, isPlaying: Bool, elapsed: Double, duration: Double) {
        #if canImport(MediaPlayer)
        guard let song else {
            if lastSongID != nil {
                MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
                lastSongID = nil
                lastSecond = -1
                lastPlaying = nil
            }
            return
        }

        let second = Int(elapsed)
        let songChanged = lastSongID != song.id
        if !songChanged, second == lastSecond, isPlaying == lastPlaying {
            return
        }
        lastSongID = song.id
        lastSecond = second
        lastPlaying = isPlaying

        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyTitle] = song.title
        info[MPMediaItemPropertyArtist] = song.artistName
        info[MPMediaItemPropertyAlbumTitle] = song.album?.title ?? ""
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        #endif
    }
}
