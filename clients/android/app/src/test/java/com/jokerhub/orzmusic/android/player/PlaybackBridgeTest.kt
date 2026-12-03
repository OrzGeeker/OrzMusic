package com.jokerhub.orzmusic.android.player

import androidx.media3.common.MediaItem
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 同进程直连的**退化路径**：拿不到播放器时必须老实返回 false，
 * 让调用方回落到 `MediaController`，不能假装成功。
 */
class PlaybackBridgeTest {

    private val item = MediaItem.Builder().setMediaId("song-1").build()

    @Test
    fun playDirectFailsWithoutAPlayer() {
        PlaybackBridge.player = null
        assertFalse(PlaybackBridge.playDirect(item))
        assertFalse(PlaybackBridge.stopDirect())
    }

    @Test
    fun directPathIsOnByDefault() {
        assertTrue(PlaybackBridge.directEnabled)
    }
}
