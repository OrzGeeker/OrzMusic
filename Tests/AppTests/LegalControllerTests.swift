import Foundation
import Testing
import VaporTesting
@testable import App

/// `/license`（WEB-02）与 `/privacy`（WEB-03）页面，以及 `Resources/Legal/` 与源头文件同步。
@Suite(.serialized) struct LegalControllerTests {

    private func makeApp() async throws -> Application {
        let app = try await Application.make(.testing)
        app.views.use(.leaf)
        try app.register(collection: LegalController())
        return app
    }

    @Test func testLicensePageRendersGPLTextAndSourceLinks() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }

        try await app.test(.GET, "/license") { response in
            #expect(response.status == .ok)
            let body = response.body.string
            #expect(body.contains("GNU GENERAL PUBLIC LICENSE"))
            #expect(body.contains("GPL-3.0-or-later"))
            #expect(body.contains("<meta name=\"orzmusic-version\" content=\"\(AppVersion.current)\">"))
            #expect(body.contains("服务端 v\(AppVersion.current)"))
            let version = AppVersion.current
            let tag = version == "development" ? "main" : "v\(version)"
            #expect(body.contains("https://github.com/OrzGeeker/OrzMusic/tree/\(tag)"))
            #expect(body.contains("https://github.com/OrzGeeker/OrzAudioCore/tree/v1.6.1"))
            #expect(body.contains("libsidplayfp"))
            // 渲染器不能把 GPL 全文转义成实体
            #expect(!body.contains("&lt;pre"))
        }
    }

    @Test func testPrivacyPageRendersPolicy() async throws {
        let app = try await makeApp()
        defer { scheduleShutdown(app) }

        try await app.test(.GET, "/privacy") { response in
            #expect(response.status == .ok)
            let body = response.body.string
            #expect(body.contains("隐私政策"))
            #expect(body.contains("824219521@qq.com"))
            #expect(body.contains("Cookie"))
            #expect(body.contains("<table>"))
        }
    }

    @Test func testLegalResourcesAreSyncedWithSources() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let pairs = [
            ("Resources/Legal/GPL-3.0.txt", "clients/android/LICENSE"),
            ("Resources/Legal/privacy-policy.md", "Docs/compliance/privacy-policy.md"),
            ("Resources/Legal/THIRD_PARTY_NOTICES.md", "clients/apple/THIRD_PARTY_NOTICES.md"),
        ]
        for (synced, source) in pairs {
            let a = try String(contentsOf: root.appendingPathComponent(synced), encoding: .utf8)
            let b = try String(contentsOf: root.appendingPathComponent(source), encoding: .utf8)
            #expect(a == b, "\(synced) 与 \(source) 不一致 —— 跑一次 ./script/sync-legal.sh")
        }
        let lockData = try Data(contentsOf: root.appendingPathComponent("audio-core-sdk.lock.json"))
        let lock = try #require(JSONSerialization.jsonObject(with: lockData) as? [String: Any])
        let tag = try String(contentsOf: root.appendingPathComponent("Resources/Legal/OrzAudioCore.version"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(tag == (lock["tag"] as? String))
    }

    @Test func testMarkdownLiteRendersSubset() {
        let html = MarkdownLite.render("""
        # Title

        Text with **bold**, `code` and [link](https://example.com).

        | A | B |
        |---|---|
        | 1 | 2 |

        - one
        - two

        1. first
        2. second

        > quote
        """)
        #expect(html.contains("<h1>Title</h1>"))
        #expect(html.contains("<strong>bold</strong>"))
        #expect(html.contains("<code>code</code>"))
        #expect(html.contains("<a href=\"https://example.com\""))
        #expect(html.contains("<table><thead><tr><th>A</th><th>B</th></tr></thead>"))
        #expect(html.contains("<ul><li>one</li><li>two</li></ul>"))
        #expect(html.contains("<ol><li>first</li><li>second</li></ol>"))
        #expect(html.contains("<blockquote><p>quote</p></blockquote>"))
    }
}
