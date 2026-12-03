package com.jokerhub.orzmusic.core.util

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/**
 * 预热交接的状态机：`prepare` / `take` 在**两个线程**上，中间隔着几十到几百 ms 的 open。
 *
 * 锁住四条容易写错的性质：
 * 1. take 撞上进行中的 open 时**等**它，而不是再 open 一次（否则比不预热还慢）；
 * 2. 预热的「下一首」不能被「当前这首」的 take 顺手扔掉（这是实测到的真 bug）；
 * 3. take 超时/淘汰的句柄一定被销毁（不能泄漏）；
 * 4. 句柄只会被销毁一次（double close 会崩 native）。
 */
class WarmHandlesTest {

    private class Handle(val id: String)

    private fun warm(
        closed: MutableList<String>,
        capacity: Int = 2,
        timeoutMs: Long = 2_000L,
    ) = WarmHandles<String, Handle>(
        closer = { closed += it.id },
        capacity = capacity,
        takeTimeoutMs = timeoutMs,
    )

    @Test
    fun takeWaitsForAnInFlightPrepare() {
        val closed = mutableListOf<String>()
        val slot = warm(closed)
        val started = CountDownLatch(1)

        val producer = Thread {
            slot.prepare("a") {
                started.countDown()
                Thread.sleep(120)
                Handle("h-a")
            }
        }
        producer.start()
        assertTrue(started.await(2, TimeUnit.SECONDS))

        val taken = slot.take("a")
        producer.join(2_000)

        assertEquals("h-a", taken?.id)
        assertEquals("所有权转移后不应被销毁", emptyList<String>(), closed)
        assertFalse(slot.isWarm("a"))
    }

    @Test
    fun takeTimeoutReturnsNullAndCleansUpLater() {
        val closed = mutableListOf<String>()
        val slot = warm(closed, timeoutMs = 50)
        val started = CountDownLatch(1)

        val producer = Thread {
            slot.prepare("a") {
                started.countDown()
                Thread.sleep(200)
                Handle("h-a")
            }
        }
        producer.start()
        assertTrue(started.await(2, TimeUnit.SECONDS))

        assertNull("等太久就走冷路径", slot.take("a"))
        producer.join(2_000)
        assertEquals("超时后完成必须销毁，不能泄漏", listOf("h-a"), closed)
    }

    @Test
    fun takingTheCurrentSongDoesNotDropTheWarmedNextSong() {
        val closed = mutableListOf<String>()
        val slot = warm(closed)
        slot.prepare("next") { Handle("h-next") }

        assertNull("当前这首没有预热，走冷路径", slot.take("current"))
        assertTrue("下一首的预热必须还在", slot.isWarm("next"))
        assertEquals(emptyList<String>(), closed)

        assertEquals("h-next", slot.take("next")?.id)
    }

    @Test
    fun takeOnHitTransfersOwnershipExactlyOnce() {
        val closed = mutableListOf<String>()
        val slot = warm(closed)
        slot.prepare("a") { Handle("h-a") }

        assertEquals("h-a", slot.take("a")?.id)
        assertNull(slot.take("a"))
        assertEquals(emptyList<String>(), closed)
    }

    @Test
    fun failedPrepareDoesNotServeAHandle() {
        val closed = mutableListOf<String>()
        val slot = warm(closed)

        assertFalse(slot.prepare("a") { null })
        assertNull(slot.take("a"))
        assertEquals(emptyList<String>(), closed)
    }

    @Test
    fun repeatedPrepareForSameKeyRunsOnce() {
        val calls = AtomicInteger()
        val slot = warm(mutableListOf())
        assertTrue(slot.prepare("a") { calls.incrementAndGet(); Handle("h-a") })
        assertTrue(slot.prepare("a") { calls.incrementAndGet(); Handle("h-b") })
        assertEquals("同 key 不该重复 open", 1, calls.get())
    }

    @Test
    fun overflowEvictsTheOldestAndClosesIt() {
        val closed = mutableListOf<String>()
        val slot = warm(closed, capacity = 2)
        slot.prepare("a") { Handle("h-a") }
        slot.prepare("b") { Handle("h-b") }
        slot.prepare("c") { Handle("h-c") }

        assertEquals(listOf("h-a"), closed)
        assertEquals(listOf("b", "c"), slot.keys)
    }

    @Test
    fun clearClosesEverythingOnce() {
        val closed = mutableListOf<String>()
        val slot = warm(closed)
        slot.prepare("a") { Handle("h-a") }
        slot.prepare("b") { Handle("h-b") }

        slot.clear()
        slot.clear()
        assertEquals(listOf("h-a", "h-b"), closed)
        assertTrue(slot.keys.isEmpty())
    }
}
