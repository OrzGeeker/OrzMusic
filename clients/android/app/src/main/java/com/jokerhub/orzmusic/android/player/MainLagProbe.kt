package com.jokerhub.orzmusic.android.player

import android.os.Handler
import android.os.Looper
import android.os.SystemClock

/**
 * 主线程排队延迟探针（仅 debug / 诊断用，`-e main_lag 1` 打开）。
 *
 * 为什么要它：切歌打点显示「IO 侧 19ms 干完，回到主线程等了 200ms」。
 * 但「等 200ms」可能是主线程真的忙（动画/重组），也可能只是协程调度抖动。
 * 这个探针从后台线程每 250ms 往主线程 post 一个空任务，量它多久被执行：
 *
 * - 排队延迟常年 < 16ms：主线程不忙，切歌那 200ms 不是 UI 造成的，别去优化 UI；
 * - 排队延迟常年 > 50ms：主线程被持续占满，限帧/减少重组才有意义。
 */
object MainLagProbe {

    private val handler = Handler(Looper.getMainLooper())

    @Volatile
    private var running = false

    fun start(seconds: Int = 20) {
        if (running) return
        running = true
        val intervalMs = 250L
        val iterations = (seconds * 1000 / intervalMs).toInt()
        Thread({
            val lags = LongArray(iterations)
            for (index in 0 until iterations) {
                val posted = SystemClock.elapsedRealtime()
                val latch = java.util.concurrent.CountDownLatch(1)
                handler.post {
                    lags[index] = SystemClock.elapsedRealtime() - posted
                    latch.countDown()
                }
                latch.await(2, java.util.concurrent.TimeUnit.SECONDS)
                Thread.sleep(intervalMs)
            }
            val sorted = lags.filter { it > 0 }.sorted()
            if (sorted.isNotEmpty()) {
                android.util.Log.i(
                    "OrzPerf",
                    "mainLag count=${sorted.size} min=${sorted.first()}ms " +
                        "median=${sorted[sorted.size / 2]}ms p90=${sorted[(sorted.size * 9 / 10).coerceAtMost(sorted.lastIndex)]}ms " +
                        "max=${sorted.last()}ms"
                )
            }
            running = false
        }, "orz-main-lag-probe").apply { isDaemon = true }.start()
    }
}
