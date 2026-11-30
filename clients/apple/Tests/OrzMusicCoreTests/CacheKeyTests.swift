import Testing
@testable import OrzMusicCore

struct CacheKeyTests {

    @Test func `Raw key uses id and lowercased format`() {
        #expect(
            CacheKey.raw(Song(id: "72733BE6", fileFormat: "MOD")) == "raw/72733BE6.mod"
        )
    }

    @Test func `Raw key falls back to bin`() {
        #expect(CacheKey.raw(Song(id: "x", fileFormat: "")) == "raw/x.bin")
    }
}
