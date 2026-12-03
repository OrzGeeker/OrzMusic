package com.jokerhub.orzmusic.android.player

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionError
import androidx.media3.session.SessionResult
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import com.jokerhub.orzmusic.android.MainActivity
import com.jokerhub.orzmusic.core.playback.SubsongInfo

/**
 * 后台播放宿主。
 *
 * `MediaSession` 现在绑在 [OrzPlaybackPlayer] 上（而不是裸 ExoPlayer）：
 * 模块/芯片音乐走 `PcmStream` + `AudioTrack` 流式解码，容器音频走内部 ExoPlayer，
 * 对外仍然是同一个 `Player`，所以通知栏 / 锁屏 / 耳机线控行为不变。
 *
 *   · 按 HOME / 锁屏后播放继续（前台服务 + MediaSession）
 *   · 通知栏 / 锁屏 / 耳机线控由 Media3 默认通知提供
 *   · Activity 销毁不会停止播放；重新进入时重新连接 controller
 *
 * 声场 PCM 采样：ExoPlayer 那条腿挂在 AudioSink 的 processor 上；
 * 本地解码那条腿在 [NativePcmPlayback] 的写线程里调用同一个分析器。
 */
@androidx.annotation.OptIn(UnstableApi::class)
class PlaybackService : MediaSessionService() {

    private var mediaSession: MediaSession? = null
    private var player: OrzPlaybackPlayer? = null

    override fun onCreate() {
        super.onCreate()
        setMediaNotificationProvider(OrzMediaNotificationProvider(this))

        val visualizer = VisualizerAudioProcessor()
        val created = OrzPlaybackPlayer(this, visualizer)
        player = created
        // 同进程直连：UI 切歌时不再走 MediaController 的五条异步命令。
        PlaybackBridge.player = created

        created.addListener(object : androidx.media3.common.Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                // 暂停/播完时把声场归零，避免停在最后一帧。
                if (!isPlaying) VisualizerBus.reset()
            }
        })

        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val sessionActivity = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val previousCommand = SessionCommand(PlaybackActions.PREVIOUS, Bundle.EMPTY)
        val nextCommand = SessionCommand(PlaybackActions.NEXT, Bundle.EMPTY)
        val customLayout = listOf(
            CommandButton.Builder(CommandButton.ICON_PREVIOUS)
                .setSessionCommand(previousCommand)
                .setDisplayName("上一首")
                .setSlots(CommandButton.SLOT_BACK)
                .build(),
            CommandButton.Builder(CommandButton.ICON_NEXT)
                .setSessionCommand(nextCommand)
                .setDisplayName("下一首")
                .setSlots(CommandButton.SLOT_FORWARD)
                .build()
        )

        mediaSession = MediaSession.Builder(this, created)
            .setSessionActivity(sessionActivity)
            .setCustomLayout(customLayout)
            .setCallback(object : MediaSession.Callback {
                /**
                 * 自定义命令必须在连接时显式放行，否则本进程的 `MediaController`
                 * 调 `sendCustomCommand` 会直接被拒（子歌列表就走这条路）。
                 */
                override fun onConnect(
                    session: MediaSession,
                    controller: MediaSession.ControllerInfo
                ): MediaSession.ConnectionResult {
                    val commands = MediaSession.ConnectionResult.DEFAULT_SESSION_COMMANDS
                        .buildUpon()
                        .let { builder ->
                            PlaybackActions.allSessionCommands().forEach(builder::add)
                            builder.build()
                        }
                    return MediaSession.ConnectionResult.AcceptedResultBuilder(session)
                        .setAvailableSessionCommands(commands)
                        .build()
                }

                override fun onCustomCommand(
                    session: MediaSession,
                    controller: MediaSession.ControllerInfo,
                    customCommand: SessionCommand,
                    args: Bundle
                ): ListenableFuture<SessionResult> {
                    when (customCommand.customAction) {
                        PlaybackActions.PREVIOUS -> PlaybackCommandBridge.previous()
                        PlaybackActions.NEXT -> PlaybackCommandBridge.next()
                        PlaybackActions.PLAY_SUBSONG -> {
                            val index = args.getInt(PlaybackActions.KEY_SUBSONG_INDEX, -1)
                            if (index < 0) {
                                return Futures.immediateFuture(
                                    SessionResult(SessionError.ERROR_BAD_VALUE)
                                )
                            }
                            created.selectSubsong(index)
                        }
                        PlaybackActions.SUBSONGS -> {
                            return Futures.immediateFuture(
                                SessionResult(SessionResult.RESULT_SUCCESS, PlaybackActions.encode(created.subsongs()))
                            )
                        }
                    }
                    return Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
                }
            })
            .build()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = mediaSession

    override fun onTaskRemoved(rootIntent: Intent?) {
        val current = mediaSession?.player
        // 从最近任务划掉时：还在播就继续（用户可能锁屏/戴耳机），否则退出。
        if (current == null || !current.playWhenReady || current.mediaItemCount == 0) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        if (PlaybackBridge.player === player) PlaybackBridge.player = null
        mediaSession?.run {
            player.release()
            release()
        }
        mediaSession = null
        player = null
        VisualizerBus.reset()
        super.onDestroy()
    }
}

object PlaybackActions {
    const val PREVIOUS = "com.jokerhub.orzmusic.android.PREVIOUS"
    const val NEXT = "com.jokerhub.orzmusic.android.NEXT"

    /** 多曲文件的子歌列表：请求 → `SessionResult.extras` 里回 `subsong_*` 数组。 */
    const val SUBSONGS = "com.jokerhub.orzmusic.android.SUBSONGS"
    /** 切子歌：`args.getInt(KEY_SUBSONG_INDEX)`。 */
    const val PLAY_SUBSONG = "com.jokerhub.orzmusic.android.PLAY_SUBSONG"

    const val KEY_SUBSONG_INDEX = "subsong_index"
    private const val KEY_INDEX = "subsong_indices"
    private const val KEY_TITLE = "subsong_titles"
    private const val KEY_DURATION = "subsong_durations"
    private const val KEY_DEFAULT = "subsong_defaults"

    fun allSessionCommands(): List<SessionCommand> = listOf(
        SessionCommand(PREVIOUS, Bundle.EMPTY),
        SessionCommand(NEXT, Bundle.EMPTY),
        SessionCommand(SUBSONGS, Bundle.EMPTY),
        SessionCommand(PLAY_SUBSONG, Bundle.EMPTY)
    )

    /**
     * `SubsongInfo` ↔ `Bundle`。`MediaSession` 的 `SessionResult.extras` 只能放
     * 基本类型，所以数组按字段分开传。
     */
    fun encode(subsongs: List<SubsongInfo>): Bundle = Bundle().apply {
        putIntArray(KEY_INDEX, subsongs.map { it.index }.toIntArray())
        putStringArray(KEY_TITLE, subsongs.map { it.title }.toTypedArray())
        putLongArray(KEY_DURATION, subsongs.map { it.durationMs }.toLongArray())
        putBooleanArray(KEY_DEFAULT, subsongs.map { it.isDefault }.toBooleanArray())
    }

    fun decode(bundle: Bundle?): List<SubsongInfo> {
        if (bundle == null) return emptyList()
        val indices = bundle.getIntArray(KEY_INDEX) ?: return emptyList()
        val titles = bundle.getStringArray(KEY_TITLE)
        val durations = bundle.getLongArray(KEY_DURATION)
        val defaults = bundle.getBooleanArray(KEY_DEFAULT)
        return indices.indices.map { position ->
            SubsongInfo(
                index = indices[position],
                title = titles?.getOrNull(position),
                durationMs = durations?.getOrNull(position) ?: -1L,
                isDefault = defaults?.getOrNull(position) ?: false
            )
        }
    }
}
