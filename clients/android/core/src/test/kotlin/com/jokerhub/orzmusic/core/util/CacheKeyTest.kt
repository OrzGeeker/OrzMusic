package com.jokerhub.orzmusic.core.util

import com.jokerhub.orzmusic.core.model.Song
import org.junit.Assert.assertEquals
import org.junit.Test

class CacheKeyTest {

    @Test
    fun `raw key prefers the CAS hash over the database id`() {
        val song = Song(id = "72733BE6", fileFormat = "MOD", sha256 = "9f2c")
        assertEquals("raw/9f2c/orzaudio-1.5.0-full-abc.mod",
            CacheKey.raw(song, "orzaudio-1.5.0-full-abc"))
    }

    @Test
    fun `raw key falls back to the id for older servers`() {
        val song = Song(id = "72733BE6", fileFormat = "MOD")
        assertEquals("raw/72733BE6/fp.mod", CacheKey.raw(song, "fp"))
    }

    @Test
    fun `raw key without a fingerprint stays usable`() {
        assertEquals("raw/x.bin", CacheKey.raw(Song(id = "x", fileFormat = "")))
    }

    @Test
    fun `path segments mirror the key`() {
        val song = Song(id = "id", fileFormat = "XM", sha256 = "abc")
        assertEquals(listOf("raw", "abc", "fp.xm"), CacheKey.rawPathSegments(song, "fp"))
    }
}
