import AVFoundation
import OrzMusicCore
import OrzMusicNative
import os.lock

/// `AVPlayer` 适配器。
///
/// 只负责「把 URL 放出来 / 暂停 / seek / 报错」，不拥有队列、不选策略。
/// 模块格式走 `AVAudioEngine` + PCM 管线，但对上层的 `OrzAudioPlayer` 契约不变。
///
/// 声场：AVPlayer 不暴露 PCM，这里用 `MTAudioProcessingTap` 挂在 `AVPlayerItem`
/// 的 audioMix 上取一份只读采样，算法与原生播放器同一份 `SpectrumAnalyzer`。
/// tap 建不出来（老系统 / 容器不支持）就静默跳过，播放本身不受影响。
final class AVPlayerAudioPlayer: OrzAudioPlayer {
    private let player = AVPlayer()
    private var endObserver: NSObjectProtocol?
    private var failedObserver: NSObjectProtocol?
    private var expectedDurationMs = 0

    var onPlayingChanged: ((Bool) -> Void)?
    var onEnded: (() -> Void)?
    var onError: ((String) -> Void)?

    /// 声场数据（0…1 的 48 根柱子），主线程回调。
    var onSpectrum: (([Float]) -> Void)? {
        didSet {
            guard onSpectrum != nil, let item = player.currentItem, spectrumTap == nil else { return }
            attachSpectrumTap(to: item, asset: item.asset)
        }
    }

    private var spectrumTap: MTAudioProcessingTap?
    private var spectrumBox: SpectrumTapBox?
    private var spectrumLoadingTask: Task<Void, Never>?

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
        spectrumLoadingTask?.cancel()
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
        detachSpectrumTap()
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        if onSpectrum != nil { attachSpectrumTap(to: item, asset: asset) }
        player.replaceCurrentItem(with: item)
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
        detachSpectrumTap()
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

    // MARK: - 声场（MTAudioProcessingTap）

    private func attachSpectrumTap(to item: AVPlayerItem, asset: AVAsset) {
        spectrumLoadingTask?.cancel()
        spectrumLoadingTask = Task { [weak self] in
            guard let self else { return }
            let tracks = try? await asset.loadTracks(withMediaType: .audio)
            guard let track = tracks?.first, !Task.isCancelled else { return }
            await MainActor.run {
                guard self.player.currentItem === item else { return }
                self.applyTap(to: item, track: track)
            }
        }
    }

    private func applyTap(to item: AVPlayerItem, track: AVAssetTrack) {
        let box = SpectrumTapBox { [weak self] levels in
            self?.onSpectrum?(levels)
        }
        guard let tap = SpectrumTapBox.makeTap(box: box) else { return }

        let parameters = AVMutableAudioMixInputParameters(track: track)
        parameters.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        // 对正在播放的 item 也设置一次：新版 AVFoundation 会在下一个 buffer 生效，
        // 老版本忽略也不影响播放（下次 play() 会带着 mix 一起新建 item）。
        item.audioMix = mix
        spectrumTap = tap
        spectrumBox = box
    }

    private func detachSpectrumTap() {
        spectrumLoadingTask?.cancel()
        spectrumLoadingTask = nil
        spectrumBox?.stop()
        spectrumBox = nil
        spectrumTap = nil
        player.currentItem?.audioMix = nil
    }
}

/// tap 回调与播放器之间的共享状态。`@unchecked Sendable`：`process` 在实时线程，
/// 其它字段只在主线程/串行队列上改。
final class SpectrumTapBox: @unchecked Sendable {
    private let analyzer = SpectrumAnalyzer()
    private let queue = DispatchQueue(label: "cn.jokerhub.orzmusic.spectrum.player", qos: .userInitiated)
    private let publish: ([Float]) -> Void
    private var lastPublish: CFAbsoluteTime = 0
    private var sampleRate: Double = 44_100
    private var channels: Int = 2
    private var isInterleaved = false
    private var mono: [Float] = []
    private var busy = false
    private var stopped = false

    init(publish: @escaping ([Float]) -> Void) {
        self.publish = publish
    }

    func stop() {
        stopped = true
        analyzer.reset()
    }

    static func makeTap(box: SpectrumTapBox) -> MTAudioProcessingTap? {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            // 必须 retained：tap 可能比 player 持有的 box 引用活得更久
            // （换 item 后旧 tap 仍可能回调），unretained 会直接悬垂。
            clientInfo: Unmanaged.passRetained(box).toOpaque(),
            init: { _, clientInfo, tapStorageOut in
                tapStorageOut.pointee = clientInfo
            },
            finalize: { tap in
                // 与上面的 passRetained 配对：tap 销毁时释放 box。
                Unmanaged<SpectrumTapBox>
                    .fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .release()
            },
            prepare: { tap, _, format in
                let storage = MTAudioProcessingTapGetStorage(tap)
                Unmanaged<SpectrumTapBox>.fromOpaque(storage).takeUnretainedValue()
                    .configure(format.pointee)
            },
            unprepare: { tap in
                let storage = MTAudioProcessingTapGetStorage(tap)
                Unmanaged<SpectrumTapBox>.fromOpaque(storage).takeUnretainedValue().resetAnalysis()
            },
            process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
                let status = MTAudioProcessingTapGetSourceAudio(
                    tap, numberFrames, bufferListInOut, flagsOut, nil, numberFramesOut
                )
                guard status == noErr else { return }
                let storage = MTAudioProcessingTapGetStorage(tap)
                Unmanaged<SpectrumTapBox>.fromOpaque(storage).takeUnretainedValue()
                    .consume(bufferListInOut, frames: Int(numberFramesOut.pointee))
            }
        )

        var tap: MTAudioProcessingTap?
        let status = MTAudioProcessingTapCreate(
            kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PreEffects, &tap
        )
        return status == noErr ? tap : nil
    }

    fileprivate func configure(_ format: AudioStreamBasicDescription) {
        sampleRate = format.mSampleRate > 0 ? format.mSampleRate : 44_100
        channels = max(1, Int(format.mChannelsPerFrame))
        isInterleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
    }

    fileprivate func resetAnalysis() {
        analyzer.reset()
    }

    /// 实时线程：只做拷贝 + 入队，FFT 交给串行队列。
    fileprivate func consume(_ list: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        guard !stopped, frames > 0 else { return }
        guard !busy else { return }
        busy = true

        let buffers = UnsafeMutableAudioBufferListPointer(list)
        guard let first = buffers.first, let raw = first.mData else {
            busy = false
            return
        }

        var samples = [Float](repeating: 0, count: frames)
        let channelCount = max(1, min(channels, buffers.count == 1 ? Int(first.mNumberChannels) : buffers.count))
        if isInterleaved || buffers.count == 1 {
            let interleaved = raw.assumingMemoryBound(to: Float.self)
            if Int(first.mNumberChannels) > 1 {
                for frame in 0..<frames {
                    var sum: Float = 0
                    for channel in 0..<min(Int(first.mNumberChannels), channelCount) {
                        sum += interleaved[frame * Int(first.mNumberChannels) + channel]
                    }
                    samples[frame] = sum / Float(channelCount)
                }
            } else {
                samples.withUnsafeMutableBufferPointer { destination in
                    destination.baseAddress!.update(from: interleaved, count: frames)
                }
            }
        } else {
            for frame in 0..<frames {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    guard let data = buffers[channel].mData else { continue }
                    sum += data.assumingMemoryBound(to: Float.self)[frame]
                }
                samples[frame] = sum / Float(channelCount)
            }
        }

        let rate = sampleRate
        queue.async { [weak self] in
            guard let self else { return }
            let levels = samples.withUnsafeBufferPointer { buffer in
                self.analyzer.levels(mono: buffer.baseAddress!, count: frames, sampleRate: rate)
            }
            let now = CFAbsoluteTimeGetCurrent()
            if now - self.lastPublish >= 1.0 / 30.0, !self.stopped {
                self.lastPublish = now
                self.publish(levels)
            }
            self.busy = false
        }
    }
}
