package com.jokerhub.orzmusic.android.player

/**
 * 同进程内拿到**真正的播放器**（`PlaybackService` 里那个 `OrzPlaybackPlayer`）。
 *
 * 为什么需要：UI 侧的 `PlaybackController` 走的是 `MediaController` →
 * `MediaSession` → 玩家 这条链路，**每个命令都是一次跨线程/跨 binder 的异步调用**。
 * 切歌要连着发 `stop / clearMediaItems / setMediaItem / prepare / playWhenReady`
 * 五条命令，实测端到端光这一段就占 ~240ms（解码只要 ~84ms，见 `Docs/performance.md`）。
 *
 * 播放服务与 UI 在同一个进程里，所以切歌这一步可以直接调用播放器对象，把五条命令
 * 压成一次同步调用；`MediaSession` 仍然挂在同一个 `Player` 上（它只是监听者），
 * 通知栏 / 锁屏 / 耳机线控的行为不变。
 *
 * 只用**切歌**这一条最热的路径；其它命令继续走 `MediaController`，避免两套状态机
 * 互相打架。
 */
@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
object PlaybackBridge {

    @Volatile
    var player: OrzPlaybackPlayer? = null
        internal set

    /** 直接切歌（同进程快路径）。返回 false 表示当前不可用，调用方走 controller。 */
    fun playDirect(item: androidx.media3.common.MediaItem): Boolean {
        val target = player ?: return false
        return runCatching {
            target.setMediaItem(item, 0L)
            target.prepare()
            target.playWhenReady = true
            true
        }.getOrDefault(false)
    }

    /** 直接停止（同进程快路径）：避免旧曲目的关闭流程排在切歌命令前面。 */
    fun stopDirect(): Boolean {
        val target = player ?: return false
        return runCatching { target.stop(); true }.getOrDefault(false)
    }

    /**
     * 调试/对比用：关掉快路径后切歌仍走 `MediaController`。
     * 由 `-e direct_player 0` 打开（仅 debug 构建读取）。
     */
    @Volatile
    var directEnabled: Boolean = true
}
