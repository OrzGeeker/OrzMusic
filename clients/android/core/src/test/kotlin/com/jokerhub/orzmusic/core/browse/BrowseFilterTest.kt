package com.jokerhub.orzmusic.core.browse

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 浏览筛选语义：格式与分组二选一、格式优先。
 *
 * 锁住这几条是因为 2026-12-02 Apple 端出过「点分组列表没反应」的 bug，
 * 根因之一就是两个条件各自独立、没有唯一答案。Android 端与 Apple 保持同一语义。
 */
class BrowseFilterTest {

    @Test
    fun `default is unfiltered`() {
        val filter = BrowseFilter()
        assertNull(filter.queryFormat)
        assertNull(filter.queryGroup)
        assertFalse(filter.isFiltering)
    }

    @Test
    fun `group only sends group`() {
        val filter = BrowseFilter.ofGroup("retro")
        assertEquals("retro", filter.queryGroup)
        assertNull(filter.queryFormat)
        assertTrue(filter.isFiltering)
    }

    @Test
    fun `format only sends format`() {
        val filter = BrowseFilter.ofFormat("xm")
        assertEquals("xm", filter.queryFormat)
        assertNull(filter.queryGroup)
    }

    @Test
    fun `selecting a group drops the format`() {
        val filter = BrowseFilter.ofFormat("xm").let { BrowseFilter.ofGroup("retro") }
        assertNull(filter.format)
        assertEquals("retro", filter.queryGroup)
    }

    @Test
    fun `never sends format and group together`() {
        for (format in listOf("xm", "mod", "sid", "mp3")) {
            val filter = BrowseFilter.ofFormat(format)
            assertTrue("$format 应该发出 format", filter.queryFormat != null)
            assertNull("$format 不该同时发出 group", filter.queryGroup)
        }
    }

    @Test
    fun `reset clears both`() {
        val filter = BrowseFilter.ofGroup("retro").copy(format = null)
        assertFalse(filter.copy(group = null).isFiltering)
    }
}
