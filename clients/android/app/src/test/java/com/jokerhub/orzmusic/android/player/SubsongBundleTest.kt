package com.jokerhub.orzmusic.android.player

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.jokerhub.orzmusic.core.playback.SubsongInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * 子歌列表要跨 `MediaSession` 传：`SessionResult.extras` 只收基本类型，
 * 所以 [PlaybackActions] 把它摊平成四个数组。这里钉住编码/解码不丢字段。
 */
@RunWith(AndroidJUnit4::class)
class SubsongBundleTest {

    private val subsongs = listOf(
        SubsongInfo(index = 0, title = "Title Theme", durationMs = 61_000, isDefault = true),
        SubsongInfo(index = 1, title = null, durationMs = -1L, isDefault = false),
        SubsongInfo(index = 7, title = "Boss", durationMs = 12_345, isDefault = false)
    )

    @Test
    fun roundTripKeepsEveryField() {
        val decoded = PlaybackActions.decode(PlaybackActions.encode(subsongs))
        assertEquals(subsongs, decoded)
    }

    @Test
    fun emptyListStaysEmpty() {
        assertTrue(PlaybackActions.decode(PlaybackActions.encode(emptyList())).isEmpty())
        assertTrue(PlaybackActions.decode(null).isEmpty())
    }

    @Test
    fun displayNameFallsBackToIndex() {
        assertEquals("Title Theme", subsongs[0].displayName)
        assertEquals("Subsong 2", subsongs[1].displayName)
    }

    @Test
    fun everySessionCommandIsDeclaredOnce() {
        val actions = PlaybackActions.allSessionCommands().map { it.customAction }
        assertEquals(actions.distinct().size, actions.size)
        assertTrue(actions.contains(PlaybackActions.SUBSONGS))
        assertTrue(actions.contains(PlaybackActions.PLAY_SUBSONG))
    }
}
