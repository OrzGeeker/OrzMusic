import Testing
@testable import OrzMusicCore

/// 与 Android `UrlResolverTest.kt` 对齐。
struct UrlResolverTests {

    @Test func `Normalize adds scheme and trailing slash`() {
        #expect(
            UrlResolver.normalizeBaseUrl("music.example.com", fallback: "https://fallback")
                == "https://music.example.com/"
        )
        #expect(
            UrlResolver.normalizeBaseUrl("https://music.example.com", fallback: "https://fallback")
                == "https://music.example.com/"
        )
        #expect(
            UrlResolver.normalizeBaseUrl("  ", fallback: "https://fallback")
                == "https://fallback/"
        )
    }

    @Test func `Resolve joins relative paths`() {
        #expect(
            UrlResolver.resolve(baseUrl: "https://music.example.com/", path: "/api/songs/1/stream")
                == "https://music.example.com/api/songs/1/stream"
        )
        #expect(
            UrlResolver.resolve(baseUrl: "https://music.example.com", path: "api/songs/1/stream")
                == "https://music.example.com/api/songs/1/stream"
        )
    }

    @Test func `Resolve keeps absolute URLs`() {
        #expect(
            UrlResolver.resolve(baseUrl: "https://music.example.com/", path: "https://cdn.example.com/x.mod")
                == "https://cdn.example.com/x.mod"
        )
    }
}
