import AVFoundation
import OrzMusicCore

/// `AVPlayer` 适配器。
///
/// 只负责「把 URL 放出来 / 暂停 / seek / 报错」，不拥有队列、不选策略。
/// 后续接入 OrzAudioCore 后，模块格式会走 `AVAudioEngine` + PCM 管线，
/// 但对上层的 `OrzAudioPlayer` 契约不变。
final class AVPlayerAudioPlayer: OrzAudioPlayer {
    private let player = AVPlayer()
    private var endObserver: NSObjectProtocol?
    private var failedObserver: NSObjectProtocol?
    private var expectedDurationMs = 0

    var onPlayingChanged: ((Bool) -> Void)?
    var onEnded: (() -> Void)?
    var onError: ((String) -> Void)?

    private(set) var currentItemId: String?

    init() {
        player.actionAtItemEnd = .pause

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let item = notification.object as? AVPlayerItem,
                  item === self.player.currentItem
            else { return }
            self.onPlayingChanged?(false)
            self.onEnded?()
        }

        failedObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let item = notification.object as? AVPlayerItem,
                  item === self.player.currentItem
            else { return }
            let playbackError = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            let reason = playbackError?.localizedDescription ?? "未知错误"
            self.onPlayingChanged?(false)
            self.onError?("播放失败：\(reason)")
        }
    }

    deinit {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failedObserver { NotificationCenter.default.removeObserver(failedObserver) }
    }

    var isPlaying: Bool {
        player.timeControlStatus == .playing
    }

    var positionMs: Int {
        Self.milliseconds(from: player.currentTime())
    }

    var canSeek: Bool { true }

    var durationMs: Int {
        if let item = player.currentItem {
            let value = Self.milliseconds(from: item.duration)
            if value > 0 { return value }
        }
        return expectedDurationMs
    }

    var volume: Float {
        get { player.volume }
        set { player.volume = max(0, min(1, newValue)) }
    }

    func play(source: AudioSource) {
        let url: URL?
        switch source {
        case let .remote(rawURL, id, _, _, _, durationMs):
            url = URL(string: rawURL)
            currentItemId = id
            expectedDurationMs = durationMs
        case let .local(path, id, _, _, _, durationMs):
            url = URL(fileURLWithPath: path)
            currentItemId = id
            expectedDurationMs = durationMs
        }

        guard let url else {
            onError?("播放地址无效")
            return
        }

        activateAudioSession()
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.play()
        onPlayingChanged?(true)
    }

    func toggle() {
        if isPlaying {
            pause()
        } else {
            player.play()
            onPlayingChanged?(true)
        }
    }

    func pause() {
        player.pause()
        onPlayingChanged?(false)
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentItemId = nil
        expectedDurationMs = 0
        onPlayingChanged?(false)
    }

    func seek(toMs position: Int) {
        let target = CMTime(value: Int64(max(0, position)), timescale: 1000)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func release() {
        stop()
    }

    private func activateAudioSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        #endif
    }

    private static func milliseconds(from time: CMTime) -> Int {
        guard time.isNumeric, !time.isIndefinite else { return 0 }
        let seconds = CMTimeGetSeconds(time)
        guard seconds.isFinite, seconds >= 0 else { return 0 }
        return Int(seconds * 1000)
    }
}
