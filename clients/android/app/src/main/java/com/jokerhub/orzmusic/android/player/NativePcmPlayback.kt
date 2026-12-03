package com.jokerhub.orzmusic.android.player

import android.util.Log
import com.jokerhub.orzmusic.core.playback.SubsongInfo
import com.orzgeeker.audiocore.OrzAudioCore
import com.orzgeeker.audiocore.PcmStream
import java.io.File

/**
 * 「模块 / 芯片音乐」的流式播放引擎：`PcmStream`(解码线程) → [PcmAudioSink](AudioTrack)。
 *
 * 与旧的「整曲转 WAV 再交给 ExoPlayer」相比：
 * - 首播只等 2 秒缓冲，不再等全曲解码；
 * - 不落盘（raw 文件已经缓存过）；解码器支持 `ORZ_CAP_SEEK` 时直接 `orz_decoder_seek`，
 *   不支持的格式（sc68 / sid / gme 系）重开解码器**渲染快进**（实测 90 秒只要 ~22ms）；
 * - 支持 subsong。
 *
 * 生命周期（都在主线程之外调用，内部自己串行化）：
 * ```
 * val pb = NativePcmPlayback(file, format, onState) { sink -> ... }
 * pb.prepare()   // 后台线程读文件 + 建解码器
 * pb.play() / pause() / seekTo(ms) / release()
 * ```
 */
class NativePcmPlayback(
    private val file: File,
    private val format: String,
    /** 拿到解码后的采样,用来喂声场分析；在主线程之外调用。 */
    private val onSamples: (FloatArray, Int, Int) -> Unit,
    /** 状态变化回调(主线程不可保证，调用方自己切线程)。 */
    private val onState: (State, String?) -> Unit,
) {

    enum class State { BUFFERING, READY, ENDED, ERROR }

    @Volatile
    private var stream: PcmStream? = null

    /** 只保留最新的 seek 目标（`Long.MIN_VALUE` = 没有待处理请求）。 */
    @Volatile
    private var pendingSeekMs: Long = Long.MIN_VALUE

    @Volatile
    private var seekThread: Thread? = null

    @Volatile
    private var sink: PcmAudioSink? = null

    @Volatile
    private var worker: Thread? = null

    @Volatile
    private var playing = false

    @Volatile
    private var released = false

    @Volatile
    private var readyAt = 0L

    /** 收尾只允许做一次（`releaseAsync` 与 `release` 可能都到）。 */
    private val teardownStarted = java.util.concurrent.atomic.AtomicBoolean(false)

    @Volatile
    private var firstPcmLogged = false

    /** 出错信息（ERROR 状态时非空）。 */
    @Volatile
    var errorMessage: String? = null
        private set

    val sampleRate: Int get() = stream?.sampleRate ?: 0
    val channels: Int get() = stream?.channels ?: 0
    val durationMs: Long get() = stream?.durationMs ?: 0L
    val subsongCount: Int get() = stream?.subsongCount ?: 0

    /**
     * 子歌元数据。解码器句柄只在 [prepare] 里存在，所以这里在打开后拷一份，
     * 之后即使 seek 换了新句柄（重解码快进）也还能用同一份标题。
     */
    @Volatile
    var subsongs: List<SubsongInfo> = emptyList()
        private set

    @Volatile
    private var positionBaseMs = 0L

    @Volatile
    private var headBaseFrames = 0L

    /** 已播位置(毫秒)，基于 AudioTrack 播放头，暂停/恢复不会跳。 */
    val positionMs: Long
        get() {
            val track = sink ?: return positionBaseMs
            val frames = (track.playedFrames - headBaseFrames).coerceAtLeast(0L)
            val advance = frames * 1000L / track.sampleRate.coerceAtLeast(1)
            return (positionBaseMs + advance).coerceAtMost(
                durationMs.takeIf { it > 0 } ?: Long.MAX_VALUE
            )
        }

    val isPlaying: Boolean get() = playing && !released

    /** 后台准备：读文件 → createDecoder → PcmStream → AudioTrack。 */
    fun prepare() {
        if (threadForPrepare != null) return
        onState(State.BUFFERING, null)
        threadForPrepare = Thread({ doPrepare() }, "orz-native-prepare").apply {
            isDaemon = true
            start()
        }
    }

    @Volatile
    private var threadForPrepare: Thread? = null

    private fun doPrepare() {
        val prepareStarted = android.os.SystemClock.elapsedRealtime()
        // 预热句柄 / 新建句柄都在这里被接管：失败路径要负责销毁，否则会泄漏
        // 一整个解码器（sc68 那种还带模拟器状态）。
        var owned: com.orzgeeker.audiocore.AudioDecoder? = null
        try {
            if (!OrzAudioCore.isAvailable) {
                fail("当前设备没有加载 liborzaudio.so")
                return
            }
            if (!file.isFile || file.length() < 32L) {
                fail("原始文件不存在: ${file.absolutePath}")
                return
            }
            val readStarted = android.os.SystemClock.elapsedRealtime()
            // 预热命中时跳过「读文件 + 建解码器」这两步固定成本（TV 上 open 121–618ms）。
            // 放在后台准备线程里 take：命中但还在 open 时会短暂等待（上限 500ms），
            // 绝不能把这个等待放到主线程。
            val warm = WarmDecoders.take(file.absolutePath, format)
            val bytes = if (warm == null) file.readBytes() else ByteArray(0)
            val readMs = android.os.SystemClock.elapsedRealtime() - readStarted
            val openStarted = android.os.SystemClock.elapsedRealtime()
            val decoder = warm ?: OrzAudioCore.createDecoder(bytes, format)
            owned = decoder
            SwitchTrace.mark("decoder-ready")
            val openMs = android.os.SystemClock.elapsedRealtime() - openStarted
            subsongs = readSubsongs(decoder)
            val createdStream = PcmStream(decoder)
            SwitchTrace.mark("stream-ready")
            val createdSink = PcmAudioSink(createdStream.sampleRate, createdStream.channels)
            SwitchTrace.mark("sink-ready")
            if (released) {
                createdSink.close()
                createdStream.close()
                return
            }
            // PcmStream 接管句柄，之后由它的 close() 销毁。
            owned = null
            stream = createdStream
            sink = createdSink
            readyAt = android.os.SystemClock.elapsedRealtime()
            createdStream.start()
            Log.i(
                "OrzPerf",
                "prepare format=$format bytes=${bytes.size} warm=${warm != null} " +
                    "read=${readMs}ms open=${openMs}ms total=${android.os.SystemClock.elapsedRealtime() - prepareStarted}ms"
            )
            onState(State.READY, null)
            startWriter()
        } catch (t: Throwable) {
            owned?.let { runCatching { it.close() } }
            fail(t.message ?: t.javaClass.simpleName)
        }
    }

    private fun readSubsongs(decoder: com.orzgeeker.audiocore.AudioDecoder): List<SubsongInfo> {
        val count = decoder.info.subsongCount.coerceAtLeast(1)
        return (0 until count).mapNotNull { index ->
            val info = runCatching { decoder.subsongInfo(index) }.getOrNull() ?: return@mapNotNull null
            SubsongInfo(
                index = info.index,
                title = info.title,
                durationMs = info.durationMs,
                isDefault = info.isDefault
            )
        }
    }

    private fun startWriter() {
        worker = Thread({
            var buffer = FloatArray(0)
            var bufferChannels = 0
            try {
                while (!released) {
                    // 每轮重新读字段：seek 可能整条换掉 stream（重解码快进）。
                    val currentStream = stream
                    val currentSink = sink
                    if (currentStream == null || currentSink == null) {
                        Thread.sleep(20)
                        continue
                    }
                    if (!playing) {
                        Thread.sleep(20)
                        continue
                    }
                    val ch = currentStream.channels
                    val chunkFrames = 2048
                    // 缓冲区跟着通道数缓存（seek 换流时通道数一般不变）。
                    if (bufferChannels != ch) {
                        buffer = FloatArray(chunkFrames * ch)
                        bufferChannels = ch
                    }
                    val frames = currentStream.read(buffer, chunkFrames)
                    if (frames == 0) {
                        if (currentStream.isEnded) {
                            playing = false
                            onState(State.ENDED, null)
                            break
                        }
                        continue
                    }
                    if (!firstPcmLogged) {
                        firstPcmLogged = true
                        Log.i("OrzPerf", "firstPcm format=$format afterReady=${android.os.SystemClock.elapsedRealtime() - readyAt}ms")
                    }
                    onSamples(buffer, frames, ch)
                    currentSink.write(buffer, frames)
                }
            } catch (t: Throwable) {
                if (!released) fail(t.message ?: t.javaClass.simpleName)
            }
        }, "orz-native-writer").apply {
            isDaemon = true
            priority = Thread.NORM_PRIORITY + 1
            start()
        }
    }

    private fun fail(message: String) {
        errorMessage = message
        playing = false
        onState(State.ERROR, message)
    }

    fun play() {
        if (released) return
        playing = true
        sink?.let {
            it.play()
            // AudioTrack 从 stop/flush 之后需要重新 play()
        }
    }

    fun pause() {
        playing = false
        sink?.pause()
    }

    /**
     * 异步 seek：立刻把位置想成目标值（界面跟手），真正的工作在专用线程上串行做，
     * 期间新请求只覆盖旧的 —— 拖动时不会把主线程堵住。
     */
    fun requestSeek(positionMs: Long) {
        if (released) return
        val target = positionMs.coerceAtLeast(0L)
        positionBaseMs = target
        headBaseFrames = sink?.playedFrames ?: 0L
        pendingSeekMs = target
        ensureSeekThread()
    }

    private fun ensureSeekThread() {
        if (seekThread != null) return
        seekThread = Thread({
            while (!released) {
                val target = pendingSeekMs
                if (target == Long.MIN_VALUE) {
                    Thread.sleep(10)
                    continue
                }
                pendingSeekMs = Long.MIN_VALUE
                val ok = runCatching { seekTo(target) }.getOrDefault(false)
                Log.i(SEEK_TAG, "asyncSeek target=$target applied=$ok now=$positionMs")
            }
        }, "orz-native-seek").apply {
            isDaemon = true
            start()
        }
    }

    /**
     * 跳到 [positionMs]。
     *
     * 统一交给 SDK：`orz_decoder_seek` 对原生可 seek 的格式直接跳，对只能
     * “重建 + 渲染丢弃”的格式在 C 层完成（ABI 1.1 的 `ORZ_CAP_SEEK_FAST_FORWARD`）。
     * 客户端不再自己重开解码器快进。
     */
    fun seekTo(positionMs: Long): Boolean {
        val createdStream = stream ?: return false
        val createdSink = sink ?: run {
            positionBaseMs = positionMs.coerceAtLeast(0L)
            return false
        }
        val target = positionMs.coerceIn(0L, durationMs.takeIf { it > 0 } ?: positionMs.coerceAtLeast(0L))

        // flush 只能在 pause 之后；先暂停再清空，避免把还在播的数据一起丢掉。
        val wasPlaying = playing
        playing = false
        createdSink.pause()
        createdSink.flush()

        val ok = createdStream.seekTo(target)
        if (ok) {
            positionBaseMs = target
        } else {
            // 没跳成：位置交回解码器真实值，否则界面会挂在一个不存在的位置上。
            positionBaseMs = createdStream.positionMs
        }
        headBaseFrames = createdSink.playedFrames
        if (wasPlaying) {
            playing = true
            createdSink.play()
        }
        return ok
    }

    /** 该格式是否可定位（原生 seek 或 SDK 快进）。 */
    val supportsSeek: Boolean get() = stream?.info?.supportsSeek == true

    /** 切子歌；位置回到 0，返回是否成功。 */
    fun selectSubsong(index: Int): Boolean {
        val createdStream = stream ?: return false
        val createdSink = sink ?: return false
        val wasPlaying = playing
        playing = false
        createdSink.pause()
        createdSink.flush()
        val ok = createdStream.selectSubsong(index)
        if (ok) {
            positionBaseMs = 0L
            headBaseFrames = createdSink.playedFrames
        }
        if (wasPlaying) {
            playing = true
            createdSink.play()
        }
        return ok
    }

    fun setVolume(volume: Float) {
        sink?.volume = volume
    }

    /**
     * 切歌用：主线程只做「标记停止」，真正的 join/close 交到后台。
     *
     * `release()` 里的 `join` + `AudioTrack.release()` 在 TV 上实测要 100ms+，
     * 而且它卡在**下一首的起播路径**上（`stop → 切歌 → prepare`）。
     * 这些收尾工作和新曲目完全无关，没理由让用户等。
     */
    fun releaseAsync() {
        // 立刻标记停止（写线程/seek 线程会自己退出），再排到后台收尾。
        released = true
        playing = false
        reaper.execute { runCatching { teardown() } }
    }

    /** 同步释放（应用退出、引擎替换时的兜底路径）。 */
    fun release() {
        released = true
        playing = false
        teardown()
    }

    /** 真正的收尾：幂等，只做一次。 */
    private fun teardown() {
        if (!teardownStarted.compareAndSet(false, true)) return
        // 先停写线程，再关 sink，最后关 stream（PcmStream.close 内部会 cancel+join+destroy）。
        worker?.let { runCatching { it.join(1000) } }
        worker = null
        seekThread?.let { runCatching { it.join(1000) } }
        seekThread = null
        runCatching { sink?.close() }
        sink = null
        runCatching { stream?.close() }
        stream = null
    }

    private companion object {
        /** 串行收尾线程：一次只关一个引擎，避免同时释放多个 AudioTrack。 */
        private val reaper = java.util.concurrent.Executors.newSingleThreadExecutor { runnable ->
            Thread(runnable, "orz-native-reaper").apply { isDaemon = true }
        }
    }
}
