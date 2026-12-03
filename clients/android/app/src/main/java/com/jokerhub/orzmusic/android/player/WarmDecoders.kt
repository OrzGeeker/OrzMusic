package com.jokerhub.orzmusic.android.player

import android.util.Log
import com.jokerhub.orzmusic.core.util.WarmHandles
import com.orzgeeker.audiocore.AudioDecoder
import com.orzgeeker.audiocore.OrzAudioCore
import java.io.File

/**
 * 预热下一个曲目的解码器（next-handle pre-open）。
 *
 * 为什么：首播延迟的固定成本是**解码器 open**，不是下载 —— TV 上实测
 * `xm` 121ms、`sc68` 618ms（`OrzPerf` 日志），而预热过的 raw 下载只要 1ms。
 * 既然下一首的文件已经提前落盘，顺手把 open 也做掉，切歌就只剩「起流出声」。
 *
 * 语义：
 * - **只保留一个**句柄（下一首）。多留会白占内存，而且用户很少连跳两首。
 * - `prepare` 与 `take` 都是幂等的：`take` 会把所有权**转移**给
 *   [NativePcmPlayback]，由 `PcmStream.close()` 负责销毁；`take` 不到就正常 open。
 * - 预热的是别的曲子时，旧句柄立刻销毁，避免泄漏。
 *
 * 线程：`prepare` 会读文件 + 建解码器（几十到几百 ms），必须在 IO 线程调用；
 * 内部用锁串行化，`take` 可以在任意线程调用。
 */
object WarmDecoders {

    private data class Key(val path: String, val format: String)

    /**
     * 句柄表（默认容量 2）：`take` 撞上进行中的 open 会等它；预热的是「下一首」，
     * 而 `take` 可能是「当前这首」——按 key 存才不会把下一首的预热扔掉。
     */
    private val slot = WarmHandles<Key, AudioDecoder>(
        closer = { runCatching { it.close() } },
        capacity = 2,
    )

    /**
     * 预热 [path] 的解码器。返回是否预热成功。
     *
     * 已经预热过同一个文件时直接返回 true（不重复 open）。
     */
    fun prepare(path: String, format: String): Boolean {
        if (!OrzAudioCore.isAvailable || !OrzAudioCore.supports(format)) return false
        return slot.prepare(Key(path, format)) { open(path, format) }
    }

    private fun open(path: String, format: String): AudioDecoder? {
        val file = File(path)
        if (!file.isFile || file.length() < 32L) return null

        val started = android.os.SystemClock.elapsedRealtime()
        val decoder = try {
            OrzAudioCore.createDecoder(file.readBytes(), format)
        } catch (t: Throwable) {
            Log.w("OrzPerf", "warm open failed format=$format: ${t.message}")
            return null
        }
        Log.i("OrzPerf", "warm format=$format open=${android.os.SystemClock.elapsedRealtime() - started}ms")
        return decoder
    }

    /**
     * 取走 [path] 的预热句柄（所有权转移）。
     *
     * 路径或格式不匹配时销毁预热并返回 null —— 调用方照常 open。
     */
    fun take(path: String, format: String): AudioDecoder? = slot.take(Key(path, format))

    /** 丢弃预热（应用退出 / 换了曲库时调用）。 */
    fun clear() = slot.clear()

    /** 当前是否已预热（测试用）。 */
    fun isWarm(path: String, format: String): Boolean = slot.isWarm(Key(path, format))

    /** 已预热的 key（诊断用）。 */
    fun warmKeys(): List<Pair<String, String>> = slot.keys.map { it.path to it.format }
}
