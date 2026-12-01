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
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                         sampleRate: Double(stream.info.sampleRate),
                                         channels: channels,
                                         interleaved: true) else {
            throw NativeDecodeError.invalidData
        }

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
    }

    /// 实时回调：直接读进 interleaved 输出缓冲，拿不到数据就输出静音。
    private func render(isSilence: UnsafeMutablePointer<ObjCBool>,
                        frameCount: AVAudioFrameCount,
                        audioBufferList: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard let buffer = buffers.first, let raw = buffer.mData else {
            isSilence.pointee = ObjCBool(true)
            return noErr
        }
        let paused = stateLock.withLock { self.paused }
        guard !paused, let stream else {
            memset(raw, 0, Int(frameCount) * Int(buffer.mNumberChannels) * MemoryLayout<Float>.size)
            isSilence.pointee = ObjCBool(true)
            return noErr
        }

        let read = stream.read(into: raw.assumingMemoryBound(to: Float.self), frames: Int(frameCount))
        if read < Int(frameCount) {
            // Zero the tail so we never leak the previous block.
            let channels = Int(buffer.mNumberChannels)
            memset(raw.advanced(by: read * channels * MemoryLayout<Float>.size), 0,
                   (Int(frameCount) - read) * channels * MemoryLayout<Float>.size)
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
