package com.jokerhub.orzmusic.core.util

import com.jokerhub.orzmusic.core.model.Song

/**
 * 本地缓存键。
 *
 * 只有原始文件这一种键：Android 走 `PcmStream` 流式解码，不再落 WAV
 * （旧的 `wav()` / `cache/pcm/` 已随 0.8.13 删除）。
 *
 * 身份用 CAS 内容哈希 [Song.sha256]，不是数据库 id：重新扫描、换 id、同 id 内容
 * 变化都不会复用旧文件；老服务端没有 sha256 时回退到 id。
 * `fingerprint` 来自 SDK 的 `orz_build_info()`（`OrzAudioCore.cacheNamespace`），
 * 解码器修复/升级后旧 raw 自动失效，与服务端 PCM WAV 缓存同口径。
 */
object CacheKey {

    fun raw(song: Song, fingerprint: String = ""): String {
        val format = song.fileFormat.lowercase().ifBlank { "bin" }
        val identity = song.sha256.ifBlank { song.id }
        val namespace = if (fingerprint.isBlank()) "" else "/$fingerprint"
        return "raw/$identity$namespace.$format"
    }

    /** 落地用的路径段：`raw/<identity>/<fingerprint>.<format>`。 */
    fun rawPathSegments(song: Song, fingerprint: String = ""): List<String> {
        val format = song.fileFormat.lowercase().ifBlank { "bin" }
        val identity = song.sha256.ifBlank { song.id }
        val name = if (fingerprint.isBlank()) format else "$fingerprint.$format"
        return listOf("raw", identity, name)
    }
}
