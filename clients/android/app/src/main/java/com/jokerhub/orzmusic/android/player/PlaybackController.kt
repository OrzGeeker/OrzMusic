package com.jokerhub.orzmusic.android.player

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import android.os.Bundle
import androidx.media3.session.MediaController
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionToken
import com.jokerhub.orzmusic.core.playback.AudioSource
import com.jokerhub.orzmusic.core.playback.OrzAudioPlayer
import com.jokerhub.orzmusic.core.playback.SubsongInfo
import java.io.File

/**
 * [OrzAudioPlayer] 的 Android 实现。
 *
 * 真正的 ExoPlayer 在 [PlaybackService] 里；这里只是 MediaController 代理。
 * 这样按 HOME / 锁屏后 service 继续播放，通知栏/锁屏/耳机线控也能控制。
 *
 * 首次连接是异步的：连接前收到的命令先排队，连接成功后按顺序补发。
 */
class PlaybackController(context: Context) : OrzAudioPlayer {

    private val appContext = context.applicationContext
    private var controller: MediaController? = null
    private var released = false
    private var volumeValue = 1f
    private val pending = mutableListOf<(MediaController) -> Unit>()
    private val future = MediaController.Builder(
        appContext,
        SessionToken(appContext, ComponentName(appContext, PlaybackService::class.java))
    ).buildAsync()

    private var lastMediaId: String? = null

    private val listener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            if (isPlaying) SwitchTrace.mark("isPlaying")
            onPlayingChanged?.invoke(isPlaying)
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_ENDED) onEnded?.invoke()
            // 本地解码的曲目要等 prepare 完成才有子歌列表。
            if (playbackState == Player.STATE_READY) requestSubsongs()
        }

        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
            val mediaId = mediaItem?.mediaId
            if (mediaId != lastMediaId) {
                lastMediaId = mediaId
                subsongCache = emptyList()
                onSubsongsChanged?.invoke(emptyList())
                if (mediaId != null) requestSubsongs()
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            onError?.invoke(error.errorCodeName + ": " + (error.message ?: "播放失败"))
        }
    }

    init {
        future.addListener(
            {
                if (released) {
                    runCatching { MediaController.releaseFuture(future) }
                    return@addListener
                }
                val connected = runCatching { future.get() }.getOrNull()
                if (connected == null) {
                    onError?.invoke("无法连接播放服务")
                    return@addListener
                }
                controller = connected
                connected.addListener(listener)
                connected.volume = volumeValue
                // 连接前 service 可能已经在后台播放；同步一次真实状态给 UI。
                onPlayingChanged?.invoke(connected.isPlaying)
                val actions = pending.toList()
                pending.clear()
                actions.forEach { it(connected) }
            },
            ContextCompat.getMainExecutor(appContext)
        )
    }

    private fun withController(action: (MediaController) -> Unit) {
        val current = controller
        if (current != null) action(current) else pending.add(action)
    }

    override var onPlayingChanged: ((Boolean) -> Unit)? = null
    override var onEnded: (() -> Unit)? = null
    override var onError: ((String) -> Unit)? = null
    override var onSubsongsChanged: ((List<SubsongInfo>) -> Unit)? = null

    @Volatile
    private var subsongCache: List<SubsongInfo> = emptyList()

    override val isPlaying: Boolean get() = controller?.isPlaying == true
    override val currentItemId: String?
        get() = controller?.currentMediaItem?.mediaId?.takeIf { it.isNotBlank() }

    override val positionMs: Long get() = controller?.currentPosition?.coerceAtLeast(0L) ?: 0L
    override val durationMs: Long get() = controller?.duration
        ?.takeIf { it != androidx.media3.common.C.TIME_UNSET && it > 0 }
        ?: 0L

    override var volume: Float
        get() = controller?.volume ?: volumeValue
        set(value) {
            volumeValue = value.coerceIn(0f, 1f)
            controller?.volume = volumeValue
        }

    override fun play(source: AudioSource) {
        val item = source.toMediaItem()
        val started = android.os.SystemClock.elapsedRealtime()
        // 快路径：同进程直接调播放器，把 stop/clear/setMediaItem/prepare/play
        // 五条异步命令压成一次同步调用（实测这一段原本占 ~240ms 的大头）。
        if (PlaybackBridge.directEnabled && PlaybackBridge.playDirect(item)) {
            Log.i("OrzPerf", "play direct cost=${android.os.SystemClock.elapsedRealtime() - started}ms")
            SwitchTrace.mark("play-direct-return")
            return
        }
        withController { c ->
            c.stop()
            c.clearMediaItems()
            c.setMediaItem(item)
            c.prepare()
            c.playWhenReady = true
        }
        Log.i("OrzPerf", "play controller enqueue=${android.os.SystemClock.elapsedRealtime() - started}ms")
        SwitchTrace.mark("play-controller-enqueue")
    }

    override fun toggle() {
        withController { if (it.isPlaying) it.pause() else it.play() }
    }

    override fun pause() {
        withController { it.pause() }
    }

    override fun stop() {
        subsongCache = emptyList()
        onSubsongsChanged?.invoke(emptyList())
        if (PlaybackBridge.directEnabled && PlaybackBridge.stopDirect()) {
            SwitchTrace.mark("stop-direct")
            return
        }
        withController {
            it.stop()
            it.clearMediaItems()
        }
        SwitchTrace.mark("stop-controller")
    }

    override val subsongs: List<SubsongInfo> get() = subsongCache

    override fun selectSubsong(index: Int) {
        withController { controller ->
            controller.sendCustomCommand(
                SessionCommand(PlaybackActions.PLAY_SUBSONG, Bundle.EMPTY),
                Bundle().apply { putInt(PlaybackActions.KEY_SUBSONG_INDEX, index) }
            )
            // 切完子歌位置归零，本地先同步一次，等状态回推再校准。
            requestSubsongs()
        }
    }

    /**
     * 向 session 要一次子歌列表。自带 `SessionCommand` 需要 session 在 `onConnect`
     * 里放行（见 [PlaybackService]）；拿不到就按“单曲”处理。
     */
    private fun requestSubsongs() {
        val current = controller ?: return
        val future = current.sendCustomCommand(SessionCommand(PlaybackActions.SUBSONGS, Bundle.EMPTY), Bundle.EMPTY)
        // 监听器只在 future 完成后跑，这里的 get() 不会阻塞主线程。
        future.addListener(
            {
                val result = runCatching { future.get() }.getOrNull()
                val list = runCatching { PlaybackActions.decode(result?.extras) }
                    .getOrDefault(emptyList())
                if (list != subsongCache) {
                    subsongCache = list
                    onSubsongsChanged?.invoke(list)
                }
            },
            ContextCompat.getMainExecutor(appContext)
        )
    }

    override fun seekTo(positionMs: Long) {
        val target = positionMs.coerceAtLeast(0L)
        // 有 controller 才是真发出去;没有时 withController 只是排队,查日志能看出来。
        Log.i(SEEK_TAG, "controller.seekTo($target) connected=${controller != null}")
        withController { it.seekTo(target) }
    }

    override fun release() {
        released = true
        pending.clear()
        controller?.removeListener(listener)
        controller?.release()
        controller = null
        runCatching { MediaController.releaseFuture(future) }
    }

    private fun AudioSource.toMediaItem(): MediaItem {
        val builder = MediaItem.Builder()
        val metadata = MediaMetadata.Builder()
        when (this) {
            is AudioSource.Remote -> {
                builder.setUri(url)
                builder.setMediaId(id)
                if (title.isNotBlank()) metadata.setTitle(title)
                if (artist.isNotBlank()) metadata.setArtist(artist)
                if (format.isNotBlank()) metadata.setGenre(format.uppercase())
                if (durationMs > 0) metadata.setDurationMs(durationMs)
                // 跨进程唯一可靠的通道：extras 是 Bundle，tag 不是。
                formatExtras(format)?.let { metadata.setExtras(it) }
            }
            is AudioSource.Local -> {
                builder.setUri(Uri.fromFile(File(path)).toString())
                // tag = 格式 id：播放器据此决定走 PcmStream(本地解码) 还是 ExoPlayer(文件)。
                // tag 过不了 MediaController 的 Binder 序列化，所以要同时写进 metadata extras。
                if (format.isNotBlank()) builder.setTag(format.lowercase())
                builder.setMediaId(id)
                if (title.isNotBlank()) metadata.setTitle(title)
                if (artist.isNotBlank()) metadata.setArtist(artist)
                if (format.isNotBlank()) metadata.setGenre(format.uppercase())
                if (durationMs > 0) metadata.setDurationMs(durationMs)
                // 跨进程唯一可靠的通道：extras 是 Bundle，tag 不是。
                formatExtras(format)?.let { metadata.setExtras(it) }
            }
        }
        return builder.setMediaMetadata(metadata.build()).build()
    }
}
