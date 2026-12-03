package com.jokerhub.orzmusic.core.util

import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * 「预热 → 接管」的句柄表（按 key，所有权 + 进行中等待）。
 *
 * 为什么不是普通缓存，也不是单槽：
 * - 预热和消费在两个线程上 —— 先 `prepare`（几十到几百 ms 的 open），之后 `take`。
 *   `take` 撞上「还在 open」就返回 null 的话，调用方会再 open 一次，白白多付一次
 *   固定成本（实测 TV 上 356ms → 394ms，比不预热还慢），所以**要等**。
 * - 预热的是「下一首」，而 `take` 可能是「当前这首」——单槽会在这一刻把下一首的
 *   预热扔掉，于是永远预热不中。所以按 key 存，`take` 只取匹配项。
 *
 * 契约：
 * - 同 key 的 `take` 会等进行中的 `prepare`（有上限），然后接管句柄；
 * - `take` 超时返回 null，进行中的预热被标记为孤儿，完成时立刻销毁；
 * - 表满（默认 2：当前 + 下一首）时淘汰最旧的，进行中的淘汰项完成时销毁；
 * - 销毁幂等（[closer] 只会被调用一次）。
 */
class WarmHandles<K : Any, V : Any>(
    private val closer: (V) -> Unit,
    private val capacity: Int = 2,
    private val takeTimeoutMs: Long = 500L,
) {

    private class Entry<K, V>(val key: K) {
        val done = CountDownLatch(1)
        val guard = Any()

        @Volatile
        var value: V? = null

        /** 已经没人要了：完成时直接销毁。 */
        @Volatile
        var orphaned = false

        var closed = false
    }

    private val lock = Any()

    /** 插入顺序 = 淘汰顺序（最旧在前）。 */
    private val entries = LinkedHashMap<K, Entry<K, V>>()

    /** 当前持有的 key（诊断/测试用）。 */
    val keys: List<K>
        get() = synchronized(lock) { entries.keys.toList() }

    fun isWarm(key: K): Boolean = synchronized(lock) { entries.containsKey(key) }

    /**
     * 预热 [key]。[produce] 返回 null 表示失败。
     *
     * 同一个 key 已经在预热或已就绪时不会重复执行 [produce]。
     */
    fun prepare(key: K, produce: () -> V?): Boolean {
        val entry: Entry<K, V>
        var owner = false
        synchronized(lock) {
            val existing = entries[key]
            if (existing != null) {
                entry = existing
            } else {
                entry = Entry(key)
                entries[key] = entry
                owner = true
                evictOverflowLocked(protect = key)
            }
        }

        if (!owner) {
            val settled = entry.done.await(SETTLE_TIMEOUT_MS, TimeUnit.MILLISECONDS)
            return settled && entry.value != null
        }

        var produced: V? = null
        try {
            produced = produce()
        } finally {
            entry.value = produced
            val orphaned = synchronized(entry.guard) { entry.orphaned }
            entry.done.countDown()
            if (orphaned) closeOnce(entry)
        }
        return produced != null
    }

    /**
     * 取走 [key] 的预热（所有权转移）。
     *
     * 命中但还在进行时会等待，最多 [takeTimeoutMs]；超时返回 null（调用方走冷路径），
     * 进行中的预热完成时销毁。
     */
    fun take(key: K): V? {
        val entry = synchronized(lock) { entries.remove(key) } ?: return null

        if (!entry.done.await(takeTimeoutMs, TimeUnit.MILLISECONDS)) {
            synchronized(entry.guard) { entry.orphaned = true }
            return null
        }
        return entry.value
    }

    /** 丢弃全部预热（应用退出等）。 */
    fun clear() {
        val drained = synchronized(lock) {
            val all = entries.values.toList()
            entries.clear()
            all
        }
        for (entry in drained) {
            synchronized(entry.guard) { entry.orphaned = true }
            if (entry.done.await(CLEAR_TIMEOUT_MS, TimeUnit.MILLISECONDS)) closeOnce(entry)
        }
    }

    private fun evictOverflowLocked(protect: K) {
        while (entries.size > capacity) {
            val oldestKey = entries.keys.firstOrNull { it != protect } ?: return
            val entry = entries.remove(oldestKey) ?: return
            synchronized(entry.guard) { entry.orphaned = true }
            // 已完成的立刻销毁；进行中的等它完成时自己销毁。
            if (entry.done.count == 0L) closeOnce(entry)
        }
    }

    private fun closeOnce(entry: Entry<K, V>) {
        synchronized(entry.guard) {
            if (entry.closed) return
            entry.closed = true
        }
        entry.value?.let(closer)
    }

    private companion object {
        const val SETTLE_TIMEOUT_MS = 2_000L
        const val CLEAR_TIMEOUT_MS = 2_000L
    }
}
