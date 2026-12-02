import AVFoundation
import Foundation
import OrzAudioCoreStream
import OrzMusicCore
import os.lock

/// 原生流式播放的诊断指标（`-OrzStressSeek` 与压测用）。
public struct NativePlaybackDiagnostics: Sendable {
    public let decodedFrames: Int64
    public let renderedFrames: Int64
    public let underrunCount: Int
    public let seekCount: Int
    public let maxBufferedFrames: Int
}

/// 原生（模块 / 芯片音乐）播放器。
///
/// 解码与缓冲完全交给官方 `OrzAudioCoreStream.PCMStream`（解码线程 + 有界 ring +
/// 入队式 seek/subsong），本类只做平台 sink：`AVAudioSourceNode` 从 ring 拉 PCM、
/// `AVAudioSession`、音量、锁屏状态与 `OrzAudioPlayer` 契约。
/// 播放器仍不拥有队列/策略，只实现契约。
public final class NativePCMPlayer: OrzAudioPlayer {
    public var onPlayingChanged: ((Bool) -> Void)?
    public var onEnded: (() -> Void)?
    public var onError: ((String) -> Void)?

    /// 声场数据（0…1 的 48 根柱子）。在主线程回调；没装 tap 时不会触发。
    public var onSpectrum: (([Float]) -> Void)? {
        didSet { syncSpectrumTap() }
    }

    private let spectrumAnalyzer = SpectrumAnalyzer()
    private let spectrumQueue = DispatchQueue(label: "cn.jokerhub.orzmusic.spectrum", qos: .utility)
    private var spectrumTapInstalled = false
    private var lastSpectrumPublish: CFAbsoluteTime = 0
    private var spectrumMono: [Float] = []
    /// 反交织用的暂存区：只在音频线程上读写，避免实时回调里分配。
    private var scratch: [Float] = []

    private let stateLock = UnfairLock()
    private var stream: PCMStream?
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var itemID: String?
    private var metadataDurationMS = 0
    private var paused = false
    private var finished = false
    private var volumeValue: Float = 1
    private var catalog: [SubsongInfo] = []
    private var currentSubsong = 0

    public init() {}

    deinit { stop() }

    // MARK: - OrzAudioPlayer

    public var isPlaying: Bool {
        (engine?.isRunning ?? false) && !stateLock.withLock { paused }
    }

    public var positionMs: Int { stream?.positionMilliseconds ?? 0 }

    public var durationMs: Int {
        if let duration = stream?.info.duration, duration > 0 {
            return Int(duration * 1000)
        }
        return metadataDurationMS
    }

    public var currentItemId: String? { stateLock.withLock { itemID } }

    /// 原生 seek 或 SDK 的“重建 + 渲染丢弃”快进（ABI 1.1 能力位）。
    public var canSeek: Bool { stream?.info.supportsSeek ?? false }

    public var subsongs: [SubsongInfo] { stateLock.withLock { catalog } }

    public var volume: Float {
        get { volumeValue }
        set {
            volumeValue = max(0, min(1, newValue))
            engine?.mainMixerNode.outputVolume = volumeValue
        }
    }

    public var diagnostics: NativePlaybackDiagnostics {
        let values = stream?.diagnostics
        return NativePlaybackDiagnostics(
            decodedFrames: values?.decodedFrames ?? 0,
            renderedFrames: values?.renderedFrames ?? 0,
            underrunCount: values?.underrunCount ?? 0,
            seekCount: values?.seekCount ?? 0,
            maxBufferedFrames: values?.maxBufferedFrames ?? 0
        )
    }

    // MARK: - Transport

    public func play(source: AudioSource) {
        let path: String
        let id: String
        let format: String
        let metadataDuration: Int
        switch source {
        case let .local(rawPath, itemId, _, _, fileFormat, durationMs):
            path = rawPath
            id = itemId
            format = fileFormat
            metadataDuration = durationMs
        case .remote:
            onError?("原生播放器只接受已下载的 raw 文件")
            return
        }

        stopInternal(notify: false)
        do {
            let configuration = PCMStream.Configuration()
            let stream = try PCMStream.open(contentsOfFile: path, format: format,
                                            configuration: configuration)
            let catalog = SubsongCatalog.load(path: path, format: format)
            stateLock.withLock {
                itemID = id
                metadataDurationMS = metadataDuration
                paused = false
                finished = false
                currentSubsong = 0
                self.catalog = catalog.isEmpty
                    ? [SubsongInfo(index: 0, title: nil, durationMs: -1, isDefault: true)]
                    : catalog
            }
            try setUpEngine(stream: stream)
            stream.start()
            onPlayingChanged?(true)
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            onError?("原生解码失败：\(reason)")
            stopInternal(notify: false)
        }
    }

    public func toggle() {
        let isPaused = stateLock.withLock { paused }
        if isPaused { resume() } else { pause() }
    }

    public func pause() {
        guard engine != nil else { return }
        let wasPlaying = stateLock.withLock { () -> Bool in
            defer { paused = true }
            return !paused
        }
        guard wasPlaying else { return }
        stream?.pause()
        engine?.mainMixerNode.outputVolume = 0
        onPlayingChanged?(false)
    }

    public func stop() { stopInternal(notify: true) }

    public func seek(toMs position: Int) {
        guard canSeek, let stream else { return }
        do {
            try stream.seek(toMilliseconds: UInt64(max(0, position)))
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            onError?("定位失败：\(reason)")
        }
    }

    public func selectSubsong(_ index: Int) {
        guard let stream, index >= 0, index < max(1, stream.info.subsongCount) else { return }
        do {
            try stream.selectSubsong(index)
            stateLock.withLock { currentSubsong = index }
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            onError?("切换子歌失败：\(reason)")
        }
    }

    public func release() { stop() }

    // MARK: - Engine / sink

    private func resume() {
        guard let engine, let stream else { return }
        stateLock.withLock { paused = false }
        stream.resume()
        engine.mainMixerNode.outputVolume = volumeValue
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                stateLock.withLock { paused = true }
                onError?("恢复播放失败：\(error.localizedDescription)")
                return
            }
        }
        onPlayingChanged?(true)
    }

    private func setUpEngine(stream: PCMStream) throws {
        let channels = AVAudioChannelCount(stream.info.channels)
        // `AVAudioSourceNode` 只接受非交织 Float32：交织格式在 connect 时直接抛
        // ObjC 异常（不是 Swift error），会 abort 整个 App。
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                         sampleRate: Double(stream.info.sampleRate),
                                         channels: channels,
                                         interleaved: false) else {
            throw NativeDecodeError.invalidData
        }
        let maxFrames = 4096
        scratch = [Float](repeating: 0, count: maxFrames * Int(channels))

        let engine = AVAudioEngine()
        let source = AVAudioSourceNode(format: format) { [weak self] isSilence, _, frameCount, audioBufferList -> OSStatus in
            guard let self else {
                isSilence.pointee = ObjCBool(true)
                return noErr
            }
            return self.render(isSilence: isSilence, frameCount: frameCount, audioBufferList: audioBufferList)
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = volumeValue

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        #endif

        try engine.start()
        self.engine = engine
        self.sourceNode = source
        self.stream = stream
        syncSpectrumTap()
    }

    /// 实时回调：读一块交织 PCM，再分发到各声道缓冲；拿不到数据就输出静音。
    private func render(isSilence: UnsafeMutablePointer<ObjCBool>,
                        frameCount: AVAudioFrameCount,
                        audioBufferList: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        let channelCount = max(1, buffers.count)
        let frameTotal = Int(frameCount)

        let paused = stateLock.withLock { self.paused }
        guard !paused, let stream else {
            for buffer in buffers {
                if let raw = buffer.mData {
                    memset(raw, 0, Int(buffer.mDataByteSize))
                }
            }
            isSilence.pointee = ObjCBool(true)
            return noErr
        }

        if scratch.count < frameTotal * channelCount {
            scratch = [Float](repeating: 0, count: frameTotal * channelCount)
        }
        let read = scratch.withUnsafeMutableBufferPointer { target -> Int in
            guard let base = target.baseAddress else { return 0 }
            return stream.read(into: base, frames: frameTotal)
        }

        for (channel, buffer) in buffers.enumerated() {
            guard let raw = buffer.mData else { continue }
            let destination = raw.assumingMemoryBound(to: Float.self)
            if read > 0 {
                for frame in 0..<read {
                    destination[frame] = scratch[frame * channelCount + min(channel, channelCount - 1)]
                }
            }
            if read < frameTotal {
                memset(raw.advanced(by: read * MemoryLayout<Float>.size), 0,
                       (frameTotal - read) * MemoryLayout<Float>.size)
            }
        }

        isSilence.pointee = ObjCBool(read == 0)
        if read == 0, stream.isEnded, stream.bufferedFrames == 0 {
            finishOnce()
        }
        return noErr
    }

    private func finishOnce() {
        let shouldNotify = stateLock.withLock { () -> Bool in
            guard !finished else { return false }
            finished = true
            paused = true
            return true
        }
        guard shouldNotify else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.engine?.mainMixerNode.outputVolume = 0
            self.onPlayingChanged?(false)
            // 播完就把音频线程和 AVAudioSession 还回去；位置/时长保留给 UI。
            self.releaseEngine()
            self.onEnded?()
        }
    }

    private func releaseEngine() {
        removeSpectrumTap()
        engine?.stop()
        if let sourceNode, let engine {
            engine.detach(sourceNode)
        }
        engine = nil
        sourceNode = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private func stopInternal(notify: Bool) {
        stream?.close()
        stream = nil
        releaseEngine()
        stateLock.withLock {
            itemID = nil
            metadataDurationMS = 0
            paused = false
            finished = false
            catalog = []
            currentSubsong = 0
        }
        if notify { onPlayingChanged?(false) }
    }
}

extension NativePCMPlayer {
    /// 在 mixer 上装/卸 tap；`AVAudioEngine.installTap` 走主线程，重复调用是安全的。
    fileprivate func syncSpectrumTap() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.syncSpectrumTap() }
            return
        }
        guard onSpectrum != nil else { return removeSpectrumTap() }
        installSpectrumTapIfNeeded()
    }

    fileprivate func installSpectrumTapIfNeeded() {
        guard !spectrumTapInstalled, let engine else { return }
        // 回调里要用的闭包在主线程取好，音频线程只管转发，避免跨线程读 `onSpectrum`。
        let handler = onSpectrum
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] buffer, _ in
            self?.handleSpectrumTap(buffer, handler: handler)
        }
        spectrumTapInstalled = true
        spectrumAnalyzer.reset()
    }

    fileprivate func removeSpectrumTap() {
        guard spectrumTapInstalled, let engine else { return }
        engine.mainMixerNode.removeTap(onBus: 0)
        spectrumTapInstalled = false
        spectrumAnalyzer.reset()
    }

    /// 音频线程只做拷贝，FFT 在串行队列里跑，30 Hz 上限。
    private func handleSpectrumTap(_ buffer: AVAudioPCMBuffer, handler: (([Float]) -> Void)?) {
        guard let channels = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        guard frames > 0, channelCount > 0 else { return }

        if spectrumMono.count < frames {
            spectrumMono = [Float](repeating: 0, count: frames)
        }
        var monoSamples = spectrumMono
        let rate = buffer.format.sampleRate
        let isInterleaved = buffer.format.isInterleaved

        spectrumQueue.async { [analyzer = spectrumAnalyzer] in
            monoSamples.withUnsafeMutableBufferPointer { mono in
                guard let base = mono.baseAddress else { return }
                if isInterleaved {
                    let interleaved = channels[0]
                    for frame in 0..<frames {
                        var sum: Float = 0
                        for channel in 0..<channelCount {
                            sum += interleaved[frame * channelCount + channel]
                        }
                        base[frame] = sum / Float(channelCount)
                    }
                } else {
                    for frame in 0..<frames {
                        var sum: Float = 0
                        for channel in 0..<channelCount {
                            sum += channels[channel][frame]
                        }
                        base[frame] = sum / Float(channelCount)
                    }
                }
                let levels = analyzer.levels(mono: base, count: frames, sampleRate: rate)
                let now = CFAbsoluteTimeGetCurrent()
                guard now - self.lastSpectrumPublish >= 1.0 / 30.0 else { return }
                self.lastSpectrumPublish = now
                DispatchQueue.main.async { handler?(levels) }
            }
        }
    }
}

/// 用一个临时解码句柄读子歌元数据（播放器本身只持有 `PCMStream`）。
public enum SubsongCatalog {
    public static func load(path: String, format: String) -> [SubsongInfo] {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let decoder = try? OrzNativeDecoder(data: data, format: format),
              decoder.info.subsongCount > 0 else {
            return []
        }
        return decoder.subsongs()
    }
}

/// 不会在音频线程上阻塞的 unfair lock 包装。
private final class UnfairLock {
    private var lock = os_unfair_lock_s()

    func withLock<T>(_ body: () -> T) -> T {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return body()
    }
}
