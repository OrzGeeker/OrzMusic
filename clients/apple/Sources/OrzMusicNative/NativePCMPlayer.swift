import AVFoundation
import Foundation
import OrzMusicCore
import os.lock

/// 流式 PCM 播放器：OrzAudioCore 在后台解码，`AVAudioSourceNode` 从 ring buffer 取数据。
///
/// 诊断指标只在本地用于压测（`-OrzStressSeek`）；不参与播放决策。
public struct NativePlaybackDiagnostics: Sendable {
    public let decodedFrames: Int64
    public let renderedFrames: Int64
    public let underrunCount: Int
    public let seekCount: Int
    public let maxBufferedFrames: Int
}
///
/// 第一版是「整曲 WAV → AVPlayer」；这里把首播等待从「整曲解码」降到「首块解码」。
/// 播放器仍不拥有队列/策略，只实现 `OrzAudioPlayer` 契约。
public final class NativePCMPlayer: OrzAudioPlayer {
    public var onPlayingChanged: ((Bool) -> Void)?
    public var onEnded: (() -> Void)?
    public var onError: ((String) -> Void)?

    private let decodeQueue = DispatchQueue(label: "com.jokerhub.orzmusic.native-decode", qos: .userInitiated)
    private let stateLock = UnfairLock()
    private let ringLock = UnfairLock()

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var ring: StreamingRing?
    private var scratch: UnsafeMutablePointer<Float>?
    private var scratchFrames = 0
    /// Decode-side scratch: reused for every chunk so the hot path never allocates.
    private var decodeScratch: UnsafeMutablePointer<Float>?
    private var pauseGeneration = 0
    private var channels = 2
    private var sampleRate: Double = 48_000
    private var currentID: String?
    private var durationMS = 0
    private var positionFrames: Int64 = 0
    private var pendingSeekMS: UInt64?
    private var ended = false
    private var finished = false
    private var paused = false
    private var volumeValue: Float = 1
    private var workItem: DispatchWorkItem?
    private var activeDecoder: OrzNativeDecoder?
    private var generation = 0
    private var decodedFrames: Int64 = 0
    private var renderedFrames: Int64 = 0
    private var underrunCount = 0
    private var seekCount = 0
    private var maxBufferedFrames = 0
    private var seekable = false

    public init() {}

    deinit {
        stop()
    }

    public var isPlaying: Bool {
        (engine?.isRunning ?? false) && !paused
    }

    public var positionMs: Int {
        let frames = stateLock.withLock { positionFrames }
        return Int(Double(frames) / sampleRate * 1000)
    }

    public var durationMs: Int {
        stateLock.withLock { durationMS }
    }

    public var currentItemId: String? {
        stateLock.withLock { currentID }
    }

    public var canSeek: Bool {
        stateLock.withLock { seekable }
    }

    public var diagnostics: NativePlaybackDiagnostics {
        stateLock.withLock {
            NativePlaybackDiagnostics(
                decodedFrames: decodedFrames,
                renderedFrames: renderedFrames,
                underrunCount: underrunCount,
                seekCount: seekCount,
                maxBufferedFrames: maxBufferedFrames
            )
        }
    }

    public var volume: Float {
        get { volumeValue }
        set {
            volumeValue = max(0, min(1, newValue))
            let muted = stateLock.withLock { paused }
            engine?.mainMixerNode.outputVolume = muted ? 0 : volumeValue
        }
    }

    public func play(source: AudioSource) {
        stopInternal(notify: false)

        let path: String
        let itemID: String
        let format: String
        let metadataDurationMS: Int
        switch source {
        case let .local(rawPath, id, _, _, fileFormat, durationMs):
            path = rawPath
            itemID = id
            format = fileFormat
            metadataDurationMS = durationMs
        case .remote:
            onError?("原生播放器只接受已下载的 raw 文件")
            return
        }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            let decoder = try OrzNativeDecoder(data: data, format: format)
            try setUpEngine(decoder: decoder, itemID: itemID, metadataDurationMS: metadataDurationMS)
            startProducer(decoder: decoder)
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            onError?("原生解码失败：\(reason)")
        }
    }

    public func toggle() {
        guard let engine else { return }
        let isPaused = stateLock.withLock { paused }
        if isPaused {
            stateLock.withLock {
                paused = false
                pauseGeneration &+= 1
            }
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
        } else {
            pause()
        }
    }

    public func pause() {
        guard let engine else { return }
        let wasPlaying = stateLock.withLock { !paused }
        guard wasPlaying else { return }
        // 不调用 AVAudioEngine.pause()：模拟器/真机在快速 seek 后可能阻塞主线程。
        // 保留 engine 运行，只静音并让 render 回调输出静音；位置与 ring 都不推进。
        let generation = stateLock.withLock { () -> Int in
            paused = true
            pauseGeneration &+= 1
            return pauseGeneration
        }
        engine.mainMixerNode.outputVolume = 0
        onPlayingChanged?(false)

        // 立刻停 engine 会在快速 seek 后阻塞主线程（模拟器/真机都复现过），
        // 所以先静音，暂停持续一小段时间后再从后台线程停掉音频线程；
        // 这样点一下就继续播的场景不会重建引擎，长时间暂停也不白耗 CPU。
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self else { return }
            let shouldPause = self.stateLock.withLock { self.paused && self.pauseGeneration == generation }
            guard shouldPause else { return }
            self.engine?.pause()
        }
    }

    public func stop() {
        stopInternal(notify: true)
    }

    public func seek(toMs position: Int) {
        guard stateLock.withLock({ seekable }) else { return }
        let targetMS = max(0, min(position, durationMS))
        let targetFrames = Int64(Double(targetMS) / 1000 * sampleRate)
        stateLock.withLock {
            positionFrames = targetFrames
            pendingSeekMS = UInt64(targetMS)
            ended = false
            finished = false
            seekCount += 1
        }
        ringLock.withLock { ring?.clear() }
    }

    public func release() {
        stop()
    }

    // MARK: - Engine / producer

    private func setUpEngine(decoder: OrzNativeDecoder, itemID: String, metadataDurationMS: Int) throws {
        let info = decoder.info
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(info.sampleRate),
            channels: AVAudioChannelCount(info.channels),
            interleaved: false
        ) else {
            throw NativeDecodeError.invalidData
        }

        channels = info.channels
        sampleRate = Double(info.sampleRate)
        stateLock.withLock {
            currentID = itemID
            durationMS = Int(info.duration * 1000)
            if durationMS <= 0 { durationMS = metadataDurationMS }
            seekable = info.supportsSeek
            positionFrames = 0
            pendingSeekMS = nil
            ended = false
            finished = false
            paused = false
            decodedFrames = 0
            renderedFrames = 0
            underrunCount = 0
            seekCount = 0
            maxBufferedFrames = 0
        }

        let ring = StreamingRing(
            capacity: max(Int(sampleRate * 2) * channels, 8192 * channels),
            channels: channels
        )
        self.ring = ring
        scratchFrames = max(16_384, Int(sampleRate / 2))
        scratch = UnsafeMutablePointer<Float>.allocate(capacity: scratchFrames * channels)
        decodeScratch = UnsafeMutablePointer<Float>.allocate(capacity: scratchFrames * channels)

        let engine = AVAudioEngine()
        let source = AVAudioSourceNode(format: format) { [weak self] isSilence, _, frameCount, audioBufferList -> OSStatus in
            guard let self else {
                isSilence.pointee = ObjCBool(true)
                return noErr
            }
            return self.render(
                isSilence: isSilence,
                frameCount: frameCount,
                audioBufferList: audioBufferList
            )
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
        onPlayingChanged?(true)
    }

    private func startProducer(decoder: OrzNativeDecoder) {
        activeDecoder = decoder
        let item = DispatchWorkItem { [weak self] in
            self?.decodeLoop(decoder: decoder)
        }
        workItem = item
        decodeQueue.async(execute: item)
    }

    private func decodeLoop(decoder: OrzNativeDecoder) {
        let chunkFrames = 2048

        while !(workItem?.isCancelled ?? true) {
            if let seekMS = takePendingSeek() {
                do {
                    try decoder.seek(toMilliseconds: seekMS)
                } catch {
                    report(error)
                    return
                }
            }

            let paused = stateLock.withLock { self.paused }
            if paused {
                Thread.sleep(forTimeInterval: 0.02)
                continue
            }

            guard let ring else { return }
            let free = ringLock.withLock { ring.freeFrames }
            if free < chunkFrames {
                Thread.sleep(forTimeInterval: 0.004)
                continue
            }

            guard let decodeScratch else { return }
            do {
                let frames = try decoder.render(into: decodeScratch, maxFrames: chunkFrames)
                if frames <= 0 {
                    stateLock.withLock { ended = true }
                    return
                }
                let samples = frames * channels
                ringLock.withLock { ring.write(decodeScratch, count: samples) }
                let buffered = ringLock.withLock { ring.bufferedFrames }
                stateLock.withLock {
                    decodedFrames += Int64(frames)
                    maxBufferedFrames = max(maxBufferedFrames, buffered)
                }
            } catch {
                report(error)
                return
            }
        }
    }

    private func takePendingSeek() -> UInt64? {
        stateLock.withLock {
            defer { pendingSeekMS = nil }
            return pendingSeekMS
        }
    }

    private func render(
        isSilence: UnsafeMutablePointer<ObjCBool>,
        frameCount: AVAudioFrameCount,
        audioBufferList: UnsafeMutablePointer<AudioBufferList>
    ) -> OSStatus {
        let paused = stateLock.withLock { self.paused }
        if paused {
            silence(audioBufferList, frameCount: Int(frameCount))
            isSilence.pointee = ObjCBool(true)
            return noErr
        }

        let requested = min(Int(frameCount), scratchFrames)
        guard requested > 0, let ring, let scratch else {
            silence(audioBufferList, frameCount: Int(frameCount))
            isSilence.pointee = ObjCBool(true)
            return noErr
        }

        // 实时回调不能阻塞等锁；拿不到锁就这一拍输出静音，下一拍再取。
        let readFrames = ringLock.tryWithLock {
            ring.readUnlocked(into: scratch, frames: requested)
        } ?? 0

        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        if buffers.count >= channels {
            for channel in 0..<channels {
                guard let raw = buffers[channel].mData else { continue }
                let destination = raw.assumingMemoryBound(to: Float.self)
                for frame in 0..<readFrames {
                    destination[frame] = scratch[frame * channels + channel]
                }
                if readFrames < Int(frameCount) {
                    memset(destination + readFrames, 0, (Int(frameCount) - readFrames) * MemoryLayout<Float>.size)
                }
            }
        } else {
            // 非预期格式：宁可静音，也不要把错误数据写进实时回调。
            silence(audioBufferList, frameCount: Int(frameCount))
        }

        isSilence.pointee = ObjCBool(readFrames == 0)
        let isRunning = engine?.isRunning ?? false
        stateLock.withLock {
            if readFrames > 0 {
                positionFrames += Int64(readFrames)
                renderedFrames += Int64(readFrames)
            } else if isRunning && !paused && !ended {
                underrunCount += 1
            }
        }

        let shouldFinish = stateLock.withLock { ended && ring.isEmpty }
        if shouldFinish, readFrames == 0 {
            finishOnce()
        }
        return noErr
    }

    private func silence(_ audioBufferList: UnsafeMutablePointer<AudioBufferList>, frameCount: Int) {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        for buffer in buffers {
            if let data = buffer.mData {
                memset(data, 0, frameCount * MemoryLayout<Float>.size)
            }
        }
    }

    private func finishOnce() {
        let shouldNotify = stateLock.withLock { () -> Bool in
            guard !finished else { return false }
            finished = true
            return true
        }
        guard shouldNotify else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.stateLock.withLock { self.paused = true }
            self.engine?.mainMixerNode.outputVolume = 0
            self.onPlayingChanged?(false)
            // 播完就把音频线程和 AVAudioSession 还回去：整曲结束后继续跑 engine
            // 会白耗电并占着会话。位置/时长保留，UI 仍能显示这一首的终点。
            self.releaseEngine(keepPosition: true)
            self.onEnded?()
        }
    }

    /// Stops and tears down the audio graph. Called on EOS and from `stop()`.
    private func releaseEngine(keepPosition: Bool) {
        engine?.stop()
        if let sourceNode, let engine {
            engine.detach(sourceNode)
        }
        engine = nil
        sourceNode = nil
        ring = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        if !keepPosition {
            stateLock.withLock { positionFrames = 0 }
        }
    }

    private func report(_ error: Error) {
        let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        DispatchQueue.main.async { [weak self] in
            self?.onError?("原生解码失败：\(reason)")
        }
    }

    private func stopInternal(notify: Bool) {
        workItem?.cancel()
        workItem = nil
        activeDecoder?.cancel()
        activeDecoder = nil
        generation &+= 1

        // Wait for an in-flight decode iteration before the scratch buffers are
        // released below; the loop exits from its cancellation checks between
        // chunks, so this is bounded by one chunk (~50ms worst case).
        decodeQueue.sync {}

        engine?.stop()
        if let sourceNode, let engine {
            engine.detach(sourceNode)
        }
        engine = nil
        sourceNode = nil
        ring = nil
        if let scratch {
            scratch.deallocate()
            self.scratch = nil
        }
        if let decodeScratch {
            decodeScratch.deallocate()
            self.decodeScratch = nil
        }
        scratchFrames = 0
        stateLock.withLock {
            currentID = nil
            durationMS = 0
            positionFrames = 0
            pendingSeekMS = nil
            ended = false
            finished = false
            paused = false
            seekable = false
            decodedFrames = 0
            renderedFrames = 0
            underrunCount = 0
            seekCount = 0
            maxBufferedFrames = 0
        }
        if notify {
            onPlayingChanged?(false)
        }
    }
}

/// 单生产者/单消费者 ring buffer；render 回调不阻塞等锁，拿不到锁就输出静音。
private final class StreamingRing {
    private let capacityFloats: Int
    private let channels: Int
    private var storage: [Float]
    private var readIndex = 0
    private var writeIndex = 0
    private var count = 0
    private let lock = UnfairLock()

    init(capacity: Int, channels: Int) {
        self.capacityFloats = max(capacity, 4096 * channels)
        self.channels = channels
        storage = [Float](repeating: 0, count: capacityFloats)
    }

    var freeFrames: Int {
        lock.withLock { (capacityFloats - count) / channels }
    }

    var isEmpty: Bool {
        lock.withLock { count == 0 }
    }

    var bufferedFrames: Int {
        lock.withLock { count / channels }
    }

    func clear() {
        lock.withLock {
            readIndex = 0
            writeIndex = 0
            count = 0
        }
    }

    func write(_ samples: UnsafePointer<Float>, count sampleCount: Int) {
        guard sampleCount > 0 else { return }
        lock.withLock {
            let writable = min(sampleCount, capacityFloats - count)
            guard writable > 0 else { return }
            for i in 0..<writable {
                storage[writeIndex] = samples[i]
                writeIndex = (writeIndex + 1) % capacityFloats
            }
            count += writable
        }
    }

    func read(into destination: UnsafeMutablePointer<Float>, frames: Int) -> Int {
        lock.withLock {
            readUnlocked(into: destination, frames: frames)
        }
    }

    func readUnlocked(into destination: UnsafeMutablePointer<Float>, frames: Int) -> Int {
        let requested = min(frames * channels, count)
        let readable = requested - (requested % channels)
        for i in 0..<readable {
            destination[i] = storage[readIndex]
            readIndex = (readIndex + 1) % capacityFloats
        }
        count -= readable
        return readable / channels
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

    func tryWithLock<T>(_ body: () -> T) -> T? {
        guard os_unfair_lock_trylock(&lock) else { return nil }
        defer { os_unfair_lock_unlock(&lock) }
        return body()
    }
}
