package com.jokerhub.orzmusic.android.player

import android.os.SystemClock
import android.util.Log

/**
 * 切歌链路的阶段计时（debug/压测用，日志 tag `OrzPerf`）。
 *
 * 为什么需要：端到端只看到一个数字（点歌 → 出声），但中间有「下载 → 交命令 →
 * 建引擎 → 起流」四段，不拆开就只能靠猜。Apple 端对应 `OrzStressSwitch` 的
 * latency 统计。
 */
object SwitchTrace {

    @Volatile
    private var startedAt = 0L

    @Volatile
    private var label: String? = null

    fun arm(id: String) {
        startedAt = SystemClock.elapsedRealtime()
        label = id
    }

    fun mark(stage: String) {
        val current = label ?: return
        val base = startedAt
        if (base == 0L) return
        Log.i("OrzPerf", "trace id=$current $stage=${SystemClock.elapsedRealtime() - base}ms")
    }

    fun finish() {
        label = null
        startedAt = 0L
    }
}
