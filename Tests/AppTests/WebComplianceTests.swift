import Fluent
import Foundation
import Testing
import VaporTesting
@testable import App

/// WEB-06 播放列表写保护、WEB-07 HSTS、WEB-08 限流、WEB-09 robots/sitemap/OG。
@Suite(.serialized) struct WebComplianceTests {

    // MARK: - WEB-06 播放列表写保护

    private func makePlaylistApp(token: String? = "test-secret") async throws -> Application {
        let app = try await Application.make(.testing)
        app.databases.use(.sqlite(.memory), as: .sqlite)
        app.middleware.use(ErrorResponseMiddleware())
        app.migrations.add(CreateArtist())
        app.migrations.add(CreateAlbum())
        app.migrations.add(CreateSong())
        app.migrations.add(CreateSongListIndexes())
        app.migrations.add(CreateSearchTrigramIndexes())
        app.migrations.add(CreatePlaylist())
        app.migrations.add(CreatePlaylistSongPivot())
        try app.register(collection: PlaylistController(adminAPIToken: token))
        try await app.autoMigrate()
        return app
    }

    @Test func testPlaylistWritesRequireAdminTokenButReadsStayPublic() async throws {
        let app = try await makePlaylistApp()
        defer { scheduleShutdown(app) }

        struct CreateBody: Codable { let name: String }
        let body = ByteBuffer(data: try JSONEncoder().encode(CreateBody(name: "Public Read")))

        // 不带 token → 401
        try await app.test(.POST, "/api/playlists", beforeRequest: { req in
            req.body = body
            req.headers.contentType = .json
        }) { res in
            #expect(res.status == .unauthorized)
            #expect(res.body.string.contains("unauthorized"))
        }

        // 错误 token → 401
        try await app.test(.POST, "/api/playlists", beforeRequest: { req in
            req.body = body
            req.headers.contentType = .json
            req.headers.bearerAuthorization = .init(token: "wrong")
        }) { res in
            #expect(res.status == .unauthorized)
        }

        // 正确 token → 创建成功
        var playlistID: UUID?
        try await app.test(.POST, "/api/playlists", beforeRequest: { req in
            req.body = body
            req.headers.contentType = .json
            req.headers.bearerAuthorization = .init(token: "test-secret")
        }) { res in
            #expect(res.status == .ok)
            playlistID = try res.content.decode(PlaylistResponse.self).id
        }
        let id = try #require(playlistID)

        // 读操作保持公开
        try await app.test(.GET, "/api/playlists") { res in
            #expect(res.status == .ok)
        }
        try await app.test(.GET, "/api/playlists/\(id)") { res in
            #expect(res.status == .ok)
        }

        // 写操作（更新 / 删除）同样受保护
        try await app.test(.PUT, "/api/playlists/\(id)", beforeRequest: { req in
            req.body = body
            req.headers.contentType = .json
        }) { res in
            #expect(res.status == .unauthorized)
        }
        try await app.test(.DELETE, "/api/playlists/\(id)") { res in
            #expect(res.status == .unauthorized)
        }
        try await app.test(.DELETE, "/api/playlists/\(id)", beforeRequest: { req in
            req.headers.bearerAuthorization = .init(token: "test-secret")
        }) { res in
            #expect(res.status == .noContent)
        }
    }

    @Test func testPlaylistWritesFailClosedWhenAdminTokenUnconfigured() async throws {
        let app = try await makePlaylistApp(token: nil)
        defer { scheduleShutdown(app) }

        struct CreateBody: Codable { let name: String }
        try await app.test(.POST, "/api/playlists", beforeRequest: { req in
            req.body = ByteBuffer(data: try JSONEncoder().encode(CreateBody(name: "Disabled")))
            req.headers.contentType = .json
        }) { res in
            #expect(res.status == .serviceUnavailable)
            #expect(res.body.string.contains("admin_api_disabled"))
        }
    }

    // MARK: - WEB-07 HSTS

    @Test func testHSTSOnlyOnHTTPSRequests() async throws {
        let app = try await Application.make(.testing)
        defer { scheduleShutdown(app) }
        app.middleware.use(SecurityHeadersMiddleware())
        app.get("health") { _ in "ok" }

        try await app.test(.GET, "/health", beforeRequest: { req in
            req.headers.replaceOrAdd(name: "X-Forwarded-Proto", value: "https")
        }) { res in
            #expect(res.headers.first(name: "Strict-Transport-Security") == SecurityHeadersMiddleware.defaultHSTS)
        }
        try await app.test(.GET, "/health", beforeRequest: { req in
            req.headers.replaceOrAdd(name: "X-Forwarded-Proto", value: "http")
        }) { res in
            #expect(res.headers.first(name: "Strict-Transport-Security") == nil)
        }
        try await app.test(.GET, "/health") { res in
            #expect(res.headers.first(name: "Strict-Transport-Security") == nil)
        }
    }

    // MARK: - WEB-08 限流

    @Test func testRateLimitStreamAndPlaylistWritesPerIP() async throws {
        let app = try await Application.make(.testing)
        defer { scheduleShutdown(app) }
        let config = RateLimitConfiguration(
            stream: RateLimitPolicy(capacity: 2, refillPerSecond: 0),
            playlistWrite: RateLimitPolicy(capacity: 1, refillPerSecond: 0)
        )
        app.middleware.use(RateLimitMiddleware(configuration: config, limiter: TokenBucketRateLimiter(now: { Date(timeIntervalSince1970: 1_000) })))
        app.get("api", "songs", ":id", "stream") { _ in "ok" }
        app.post("api", "playlists") { _ in "ok" }
        app.get("api", "playlists") { _ in "ok" }
        let streamPath = "/api/songs/123/stream"

        for _ in 0..<2 {
            try await app.test(.GET, streamPath, beforeRequest: { req in
                req.headers.replaceOrAdd(name: "X-Forwarded-For", value: "203.0.113.1, 10.0.0.1")
            }) { res in
                #expect(res.status == .ok)
            }
        }
        try await app.test(.GET, streamPath, beforeRequest: { req in
            req.headers.replaceOrAdd(name: "X-Forwarded-For", value: "203.0.113.1, 10.0.0.1")
        }) { res in
            #expect(res.status == .tooManyRequests)
            #expect(res.headers.first(name: .retryAfter) != nil)
            #expect(res.body.string.contains("rate_limited"))
        }
        // 另一个 IP 不受影响
        try await app.test(.GET, streamPath, beforeRequest: { req in
            req.headers.replaceOrAdd(name: "X-Forwarded-For", value: "203.0.113.2")
        }) { res in
            #expect(res.status == .ok)
        }

        // 播放列表读接口不限流
        for _ in 0..<5 {
            try await app.test(.GET, "/api/playlists") { res in
                #expect(res.status == .ok)
            }
        }
        // 播放列表写接口按独立桶限流
        try await app.test(.POST, "/api/playlists", beforeRequest: { req in
            req.headers.replaceOrAdd(name: "X-Forwarded-For", value: "203.0.113.3")
        }) { res in
            #expect(res.status == .ok)
        }
        try await app.test(.POST, "/api/playlists", beforeRequest: { req in
            req.headers.replaceOrAdd(name: "X-Forwarded-For", value: "203.0.113.3")
        }) { res in
            #expect(res.status == .tooManyRequests)
        }
    }

    @Test func testRateLimitRefillsOverTime() async {
        final class Clock: @unchecked Sendable {
            var now = Date(timeIntervalSince1970: 1_000)
        }
        let clock = Clock()
        let limiter = TokenBucketRateLimiter(now: { clock.now })
        let policy = RateLimitPolicy(capacity: 1, refillPerSecond: 1)
        let first = await limiter.consume(key: "k", policy: policy)
        let second = await limiter.consume(key: "k", policy: policy)
        #expect(first.allowed)
        #expect(!second.allowed)
        #expect(second.retryAfter == 1)
        clock.now = clock.now.addingTimeInterval(1)
        let third = await limiter.consume(key: "k", policy: policy)
        #expect(third.allowed)
    }

    // MARK: - WEB-09 robots / sitemap / OG

    @Test func testRobotsAndSitemap() async throws {
        let app = try await Application.make(.testing)
        defer { scheduleShutdown(app) }
        app.databases.use(.sqlite(.memory), as: .sqlite)
        app.migrations.add(CreateArtist())
        app.migrations.add(CreateAlbum())
        app.migrations.add(CreateSong())
        try app.register(collection: SeoController())
        try await app.autoMigrate()

        let song = Song(title: "Robots", sha256: String(repeating: "b", count: 64), fileFormat: "sid", fileSize: 100)
        try await song.create(on: app.db)
        let id = try song.requireID()

        try await app.test(.GET, "/robots.txt", beforeRequest: { req in
            req.headers.replaceOrAdd(name: "Host", value: "music.example.test")
            req.headers.replaceOrAdd(name: "X-Forwarded-Proto", value: "https")
        }) { res in
            #expect(res.status == .ok)
            #expect(res.headers.contentType?.description.contains("text/plain") == true)
            let body = res.body.string
            #expect(body.contains("User-agent: *"))
            #expect(body.contains("Allow: /"))
            #expect(body.contains("Disallow: /api/admin"))
            #expect(body.contains("Disallow: /api/diagnostics"))
            #expect(body.contains("Sitemap: https://music.example.test/sitemap.xml"))
        }

        try await app.test(.GET, "/sitemap.xml", beforeRequest: { req in
            req.headers.replaceOrAdd(name: "Host", value: "music.example.test")
        }) { res in
            #expect(res.status == .ok)
            let body = res.body.string
            #expect(body.contains("<urlset"))
            #expect(body.contains("http://music.example.test/</loc>"))
            #expect(body.contains("/s/\(id)</loc>"))
        }
    }

    @Test func testHomepageHasOpenGraphMetadata() async throws {
        let app = try await Application.make(.testing)
        defer { scheduleShutdown(app) }
        app.views.use(.leaf)
        try app.register(collection: FrontendController())

        try await app.test(.GET, "/", beforeRequest: { req in
            req.headers.replaceOrAdd(name: "Host", value: "music.example.test")
            req.headers.replaceOrAdd(name: "X-Forwarded-Proto", value: "https")
        }) { res in
            #expect(res.status == .ok)
            let body = res.body.string
            #expect(body.contains("property=\"og:type\" content=\"website\""))
            #expect(body.contains("property=\"og:url\" content=\"https://music.example.test/\""))
            #expect(body.contains("property=\"og:image\" content=\"https://music.example.test/brand/orz-og-1200x630.png\""))
            #expect(body.contains("name=\"twitter:card\" content=\"summary_large_image\""))
            let version = AppVersion.current
            #expect(body.contains("<meta name=\"orzmusic-version\" content=\"\(version)\">"))
            #expect(body.contains("服务端 v\(version)"))
        }
    }

    @Test func testVersionHeaderOnResponses() async throws {
        let app = try await Application.make(.testing)
        defer { scheduleShutdown(app) }
        app.middleware.use(VersionHeaderMiddleware())
        app.get("versioned") { _ in "ok" }

        try await app.test(.GET, "/versioned") { res in
            #expect(res.headers.first(name: "X-OrzMusic-Version") == AppVersion.current)
        }
    }
}
