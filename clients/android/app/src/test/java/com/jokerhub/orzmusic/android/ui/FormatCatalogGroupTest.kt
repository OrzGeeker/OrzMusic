package com.jokerhub.orzmusic.android.ui

import com.jokerhub.orzmusic.core.model.FormatCount
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 分组计数必须与列表条数一致。
 *
 * 2026-12-03 真机故障：客户端 `extraGroups` 把 `ahx` 覆盖到「芯片与合成」，
 * 而服务端按 manifest 算进「复古主机」→ 侧栏显示 229 首、列表却是 292 首。
 * 两处修：① 服务端 `/api/songs/formats` 带 `group`，客户端优先用；
 * ② `extraGroups` 不再覆盖清单里已有的格式。
 */
class FormatCatalogGroupTest {

    @Test
    fun `server group wins over local catalog`() {
        val groups = FormatCatalog.groups(
            listOf(
                FormatCount(format = "ahx", count = 63, group = "retro"),
                FormatCount(format = "sc68", count = 120, group = "retro"),
            )
        )
        val retro = groups.first { it.id == "retro" }
        assertTrue("ahx 应在复古主机里", retro.items.any { it.id == "ahx" })
        assertEquals(183, retro.count)
        assertFalse(
            "ahx 不应同时出现在芯片与合成",
            groups.any { g -> g.id != "retro" && g.items.any { it.id == "ahx" } }
        )
    }

    @Test
    fun `missing server group falls back to manifest`() {
        val groups = FormatCatalog.groups(listOf(FormatCount(format = "ahx", count = 5)))
        val holder = groups.first { g -> g.items.any { it.id == "ahx" } }
        assertEquals("清单里 ahx 属于 retro", "retro", holder.id)
    }

    @Test
    fun `thx is not remapped away from the manifest`() {
        val groups = FormatCatalog.groups(listOf(FormatCount(format = "thx", count = 2)))
        val holder = groups.first { g -> g.items.any { it.id == "thx" } }
        assertEquals("retro", holder.id)
    }
}
