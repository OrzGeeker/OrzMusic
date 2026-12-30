import Fluent
import Foundation
import Testing
import VaporTesting
@testable import App

/// 外链分享页（issue #19）。
///
/// 这里只验证**服务端能保证的部分**：路由存在、OG/Twitter 元数据齐全、
/// 嵌入页不带外壳、未知 ID 404、基址能被 `PUBLIC_BASE_URL` 覆盖。
/// 播放行为在浏览器里跑（`Resources/Public/audio/share.js`），不在这里断言。
@Suite(.serialized) struct SharePageTests {

    private func makeApp() async throws -> Application {
        let app = try await Application.make(.testing)
        app.databases.use(.sqlite(.memory), as: .sqlite)
        app.views.use(.leaf)
        app.migrations.add(CreateArtist())
        app.migrations.add(CreateAlbum())
        app.migrations.add(CreateSong())
        try app.register(collection: ShareController())
        try await app.autoMigrate()
        return app
    }

    @discardableResult
    private func makeSong(
        _ app: Application,
        title: String = "Ocean Loader",
        format: String = "mp3",
        duration: Double? = 125
    ) async throws -> Song {
        let artist = Artist(name: "Rob Hubbard")
        try await artist.save(on: app.db)
        let album = Album(artistId: try artist.requireID(), title: "C64 Classics")
        try await album.save(on: app.db)

        let song = Song(
            title: title,
            sha256: String(repeating: "a", count: 64),
            fileFormat: format,
            fileSize: 4096,
            duration: duration
        )
        song.$artist.id = try artist.requireID()
        song.$album.id = try album.requireID()
        try await song.save(on: app.db)
        return song
    }

    @Test func testSharePageRendersOpenGraphMetadata() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }
        let song = try await makeSong(app)
        let id = try song.requireID()

        try await app.test(.GET, "/s/\(id)") { response in
            #expect(response.status == .ok)
            let body = response.body.string
            #expect(body.contains("og:type\" content=\"music.song"))
            #expect(body.contains("<meta name=\"orzmusic-version\" content=\"\(AppVersion.current)\">"))
            #expect(body.contains("og:title\" content=\"Ocean Loader · Rob Hubbard"))
            #expect(body.contains("Ocean Loader"))
            #expect(body.contains("Rob Hubbard"))
            #expect(body.contains("/s/\(id)"))
            #expect(body.contains("og:audio"))
            #expect(body.contains("twitter:card"))
            // 1.91:1 的卡片图，否则 X/Telegram 会截成方图
            #expect(body.contains("og:image:width\" content=\"1200"))
            #expect(body.contains("og:image:height\" content=\"630"))
            #expect(body.contains("/brand/orz-og-1200x630.png"))
            // 视频/播放器卡片已被 X 下线，不应再输出 twitter:player
            #expect(!body.contains("twitter:player"))
        }
    }

    @Test func testEmbedPageIsMarkedAsEmbed() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }
        let song = try await makeSong(app)
        let id = try song.requireID()

        try await app.test(.GET, "/embed/\(id)") { response in
            #expect(response.status == .ok)
            let body = response.body.string
            #expect(body.contains("is-embed"))
            #expect(body.contains("/embed/\(id)"))
        }
    }

    @Test func testDirectFileSongPointsOgAudioAtRawFile() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }
        let song = try await makeSong(app, format: "mp3")
        let id = try song.requireID()

        try await app.test(.GET, "/s/\(id)") { response in
            #expect(response.body.string.contains("/api/songs/\(id)/raw"))
        }
    }

    @Test func testWasmDecodeFormatOmitsOgAudioInsteadOfClaimingWav() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }
        // xm 走 wasmDecode：`/stream` 只是把原始模块字节吐回来，浏览器必须自己用 WASM 解码。
        // 标成 audio/wav 会让抓取方拿到放不出来的东西，所以宁可不输出 og:audio。
        let song = try await makeSong(app, format: "xm")
        let id = try song.requireID()

        try await app.test(.GET, "/s/\(id)") { response in
            let body = response.body.string
            #expect(!body.contains("og:audio"))
            #expect(!body.contains("audio/wav"))
            // noscript 兜底仍然给原始文件下载地址
            #expect(body.contains("直接下载原始文件"))
            #expect(body.contains("/api/songs/\(id)/raw"))
        }
    }

    @Test func testShareLinkCanCarryLoopMode() async throws {
        let base = "http://localhost"
        let app = try await makeApp()
        defer { scheduleShutdown(app) }
        let song = try await makeSong(app)
        let id = try song.requireID()

        try await app.test(.GET, "/s/\(id)?mode=loop") { response in
            #expect(response.status == .ok)
            let body = response.body.string
            #expect(body.contains("data-mode=\"loop\""))
            #expect(body.contains("/s/\(id)?mode=loop"))
            #expect(body.contains("/embed/\(id)?mode=loop"))
            // canonical / og:url 不带参数：内容一样，别让抓取器当两个页面
            #expect(body.contains("<link rel=\"canonical\" href=\"\(base)/s/\(id)\""))
        }

        try await app.test(.GET, "/embed/\(id)?mode=loop") { response in
            #expect(response.body.string.contains("data-mode=\"loop\""))
        }
    }

    @Test func testUnknownModeFallsBackToOnce() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }
        let song = try await makeSong(app)
        let id = try song.requireID()

        try await app.test(.GET, "/s/\(id)?mode=shuffle") { response in
            let body = response.body.string
            #expect(body.contains("data-mode=\"once\""))
            #expect(!body.contains("?mode="))
        }
    }

    @Test func testUnknownSongReturnsNotFound() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }

        try await app.test(.GET, "/s/\(UUID())") { response in
            #expect(response.status == .notFound)
        }
    }

    @Test func testBaseURLFallsBackToRequestHost() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }
        let song = try await makeSong(app)
        let id = try song.requireID()

        try await app.test(.GET, "/s/\(id)", beforeRequest: { request in
            request.headers.replaceOrAdd(name: .host, value: "music.example.com")
            request.headers.replaceOrAdd(name: "X-Forwarded-Proto", value: "https")
        }, afterResponse: { response in
            #expect(response.body.string.contains("https://music.example.com/s/\(id)"))
        })
    }

    @Test func testDurationAndMimeFormatting() {
        #expect(ShareController.durationText(nil) == "")
        #expect(ShareController.durationText(0) == "")
        #expect(ShareController.durationText(-3) == "")
        #expect(ShareController.durationText(125) == "2:05")
        #expect(ShareController.durationText(5.6) == "0:06")
        #expect(ShareController.mimeType(for: "MP3") == "audio/mpeg")
        #expect(ShareController.mimeType(for: "ogg") == "audio/ogg")
        #expect(ShareController.mimeType(for: "xm") == "audio/wav")
    }
}
