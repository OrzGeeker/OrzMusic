package com.jokerhub.orzmusic.core.util

import java.util.concurrent.CountDownLatch

/**
 * 同 key 的并发请求合并（single-flight）。
 *
 * 为什么需要：预热（`prewarmNextTrack`）和真正的 `play()` 会同时要同一首曲子的
 * 原始文件。没有合并时两边都看不到缓存、各自发一次请求 —— TV 上实测到同一首 `it`
 * 被下两次、各 ~500ms（`OrzPerf` 日志 `rawFor cached=false ms=507` ×2）。
 *
 * 语义：
 * - 同 key 只跑一次 [run] 的 block，其余调用线程等同一个结果；
 * - 结果不入缓存（文件本身已经是缓存），请求结束就从表里移除，避免常驻；
 * - 调用方线程被中断时只影响自己，不会掐掉别人正在等的请求。
 *
 * 刻意不引 `kotlinx-coroutines`：core 是纯 JVM 模块，保持零额外依赖。
 * 调用方应该在 IO 线程上使用（block 里通常就是阻塞的 HTTP 下载）。
 */
class SingleFlight<K : Any, V : Any> {

    private class Gate<V> {
        val latch = CountDownLatch(1)

        @Volatile
        var result: Result<V>? = null
    }

    private val inflight = HashMap<K, Gate<V>>()

    /** 正在进行的请求数量（测试用）。 */
    val inflightCount: Int
        get() = synchronized(inflight) { inflight.size }

    fun run(key: K, block: () -> V): V {
        val gate: Gate<V>
        val isOwner: Boolean
        synchronized(inflight) {
            val existing = inflight[key]
            if (existing != null) {
                gate = existing
                isOwner = false
            } else {
                gate = Gate()
                inflight[key] = gate
                isOwner = true
            }
        }

        if (!isOwner) {
            gate.latch.await()
            val result = gate.result ?: error("single-flight 结果缺失: $key")
            return result.getOrThrow()
        }

        try {
            val value = block()
            gate.result = Result.success(value)
            return value
        } catch (t: Throwable) {
            gate.result = Result.failure(t)
            throw t
        } finally {
            gate.latch.countDown()
            synchronized(inflight) { inflight.remove(key) }
        }
    }
}
