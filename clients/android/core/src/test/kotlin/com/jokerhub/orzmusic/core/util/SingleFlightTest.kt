package com.jokerhub.orzmusic.core.util

import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/**
 * single-flight 的行为契约。
 *
 * 背景：TV 上实测同一首 `it` 被下载了两次（预热 + play 各一次、各 ~500ms），
 * 所以「同 key 只跑一次」是性能门禁，不是可选优化。
 */
class SingleFlightTest {

    @Test
    fun concurrentCallsForSameKeyRunBlockOnce() {
        val flight = SingleFlight<String, String>()
        val calls = AtomicInteger(0)
        val start = CountDownLatch(1)
        val results = arrayOfNulls<String>(8)
        val done = CountDownLatch(results.size)

        repeat(results.size) { index ->
            Thread {
                start.await()
                results[index] = flight.run("same") {
                    calls.incrementAndGet()
                    Thread.sleep(50) // 让其他线程真的撞上「进行中」
                    "payload"
                }
                done.countDown()
            }.start()
        }

        start.countDown()
        assertTrue("等待超时", done.await(5, TimeUnit.SECONDS))
        assertEquals("同一个 key 只应该执行一次", 1, calls.get())
        results.forEach { assertEquals("payload", it) }
        assertEquals("结束后应该清空", 0, flight.inflightCount)
    }

    @Test
    fun differentKeysRunIndependently() {
        val flight = SingleFlight<String, String>()
        val calls = AtomicInteger(0)
        val done = CountDownLatch(2)

        listOf("a", "b").forEach { key ->
            Thread {
                flight.run(key) {
                    calls.incrementAndGet()
                    Thread.sleep(20)
                    key.uppercase()
                }
                done.countDown()
            }.start()
        }

        assertTrue(done.await(5, TimeUnit.SECONDS))
        assertEquals(2, calls.get())
    }

    @Test
    fun failureIsSharedWithWaitersAndTableIsCleared() {
        val flight = SingleFlight<String, String>()
        val boom = IllegalStateException("boom")
        val start = CountDownLatch(1)
        val errors = arrayOfNulls<Throwable>(3)
        val done = CountDownLatch(errors.size)

        repeat(errors.size) {
            Thread {
                start.await()
                try {
                    flight.run("bad") {
                        Thread.sleep(30)
                        throw boom
                    }
                } catch (t: Throwable) {
                    errors[it] = t
                }
                done.countDown()
            }.start()
        }

        start.countDown()
        assertTrue(done.await(5, TimeUnit.SECONDS))
        errors.forEach { assertSame("等待者应该拿到同一个异常", boom, it) }
        assertEquals("失败也要清表，否则后续永远拿到旧异常", 0, flight.inflightCount)
    }

    @Test
    fun runsAgainAfterCompletion() {
        val flight = SingleFlight<String, String>()
        val calls = AtomicInteger(0)
        repeat(3) {
            flight.run("k") { calls.incrementAndGet(); "v$it" }
            Thread.sleep(5)
        }
        assertEquals("连续调用不应该被当成同一次请求", 3, calls.get())
    }
}
