import Testing
@testable import OrzMusicCore

struct CacheKeyTests {

    @Test func `Raw key prefers the CAS hash over the database id`() {
        #expect(
            CacheKey.raw(Song(id: "72733BE6", fileFormat: "MOD", sha256: "9f2c"),
                         fingerprint: "orzaudio-1.6.0-full-abc") ==
                "raw/9f2c/orzaudio-1.6.0-full-abc.mod"
        )
    }

    @Test func `Raw key falls back to the id for older servers`() {
        #expect(
            CacheKey.raw(Song(id: "72733BE6", fileFormat: "MOD"),
                         fingerprint: "orzaudio-1.6.0-full-abc") ==
                "raw/72733BE6/orzaudio-1.6.0-full-abc.mod"
        )
    }

    @Test func `Raw key without a fingerprint stays usable`() {
        #expect(CacheKey.raw(Song(id: "x", fileFormat: "")) == "raw/x.bin")
    }

    @Test func `Path components mirror the key`() {
        let components = CacheKey.rawPathComponents(
            Song(id: "id", fileFormat: "XM", sha256: "abc"), fingerprint: "fp")
        #expect(components == ["raw", "abc", "fp.xm"])
    }
}
