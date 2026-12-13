import Fluent
import Foundation
import Vapor

/// 外链独立播放器（issue #19）。
///
/// 两条路由渲染同一个模板，差别只是 `isEmbed`：
///
/// - `GET /s/:id`     —— 可分享的独立页面，带完整 Open Graph / Twitter 元数据，
///                       任何平台抓取链接都会得到曲名、艺术家、封面和可播放的音频地址。
/// - `GET /embed/:id` —— 无外壳的嵌入版本，供 `<iframe>` 使用。
///
/// 播放逻辑**不复制**：页面直接加载 `/audio/player.js` 的 `OrzAudioPlayer`，
/// 和主播放页共用同一套解码策略（directFile / wasmDecode / serverDecode）。
///
/// 关于"分享到 X 能内嵌播放"：X 的 Player Card 文档已经下线（legacy
/// `developer.x.com/.../cards/overview/player-card` 现在 307 到 docs.x.com 首页），
/// 所以不做 `twitter:player`。分享到 X 的实际效果是"大图卡片 + 外链"，
/// 真正的内嵌播放靠我们自己的 `<iframe>` 片段。
struct ShareController: RouteCollection {

    func boot(routes: any RoutesBuilder) throws {
        routes.get("s", ":id", use: page)
        routes.get("embed", ":id", use: embed)
    }

    // MARK: - 上下文

    /// Leaf 只能读编码出来的字段：可选值、格式化字符串、布尔判定全部在 Swift 侧算好。
    struct Context: Encodable {
        let songTitle: String
        let artistText: String
        let albumText: String
        let formatLabel: String
        let durationText: String
        let description: String
        let shareURL: String
        let embedURL: String
        let canonicalURL: String
        /// `once` / `loop`：分享链接可以带默认播放模式，页面内也能切换。
        let playMode: String
        let imageURL: String
        let audioURL: String
        let audioType: String
        let siteName: String
        let hasAlbum: Bool
        let isEmbed: Bool
    }

    // MARK: - 路由

    @Sendable
    private func page(req: Request) async throws -> View {
        try await render(req: req, isEmbed: false)
    }

    @Sendable
    private func embed(req: Request) async throws -> View {
        try await render(req: req, isEmbed: true)
    }

    // MARK: - 渲染

    private func render(req: Request, isEmbed: Bool) async throws -> View {
        guard let raw = req.parameters.get("id"),
              let id = UUID(uuidString: raw),
              let song = try await Song.query(on: req.db)
                .with(\.$artist)
                .with(\.$album)
                .filter(\.$id == id)
                .first()
        else {
            throw Abort(.notFound)
        }

        let songID = song.id?.uuidString ?? id.uuidString
        let base = PublicBaseURL.resolve(req: req)
        let response = SongResponse(song: song)

        let artistText = song.artist?.name ?? "未知艺术家"
        let albumText = song.album?.title ?? "未知专辑"
        let durationText = ShareController.durationText(song.duration)
        let formatLabel = song.fileFormat.uppercased()

        // 抓取器只会看一眼 `<audio>` 的 MIME：容器格式给原始文件，
        // 芯片/模块格式走服务端解码的 WAV，保证链接本身可播放。
        let usesRaw = response.playStrategy == "directFile"
        let audioURL = base + (usesRaw ? response.rawUrl : response.streamUrl)
        let audioType = usesRaw ? ShareController.mimeType(for: song.fileFormat) : "audio/wav"

        var descriptionParts = [artistText]
        if let album = song.album?.title, !album.isEmpty {
            descriptionParts.append(album)
        }
        descriptionParts.append(formatLabel)
        if !durationText.isEmpty {
            descriptionParts.append(durationText)
        }

        // `?mode=loop` 让分享者在链接里带上默认模式；缺省就是播完停止。
        let playMode = SharePlayMode.normalize(req.query[String.self, at: "mode"])
        let modeSuffix = playMode.querySuffix

        return try await req.view.render("share", Context(
            songTitle: song.title,
            artistText: artistText,
            albumText: albumText,
            formatLabel: formatLabel,
            durationText: durationText,
            description: descriptionParts.joined(separator: " · "),
            shareURL: "\(base)/s/\(songID)\(modeSuffix)",
            embedURL: "\(base)/embed/\(songID)\(modeSuffix)",
            canonicalURL: "\(base)/s/\(songID)",
            playMode: playMode.rawValue,
            imageURL: base + "/brand/orz-og-1200x630.png",
            audioURL: audioURL,
            audioType: audioType,
            siteName: "OrzMusic",
            hasAlbum: !(song.album?.title.isEmpty ?? true),
            isEmbed: isEmbed
        ))
    }

    // MARK: - 格式化

    /// 分享页的播放模式。单曲页面只有「播一次」和「循环」两种，和主播放器的
    /// 四模式不是一套东西：这里没有队列，列表循环/随机没有意义。
    enum SharePlayMode: String {
        case once
        case loop

        static func normalize(_ raw: String?) -> SharePlayMode {
            SharePlayMode(rawValue: (raw ?? "").lowercased()) ?? .once
        }

        /// 只有非默认模式才写进链接，分享出来的地址尽量短。
        var querySuffix: String {
            self == .loop ? "?mode=loop" : ""
        }
    }

    /// `mm:ss`；时长缺失（芯片音乐常见）时返回空串，模板不输出该段。
    static func durationText(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds > 0 else { return "" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// 只覆盖 `directFile` 策略会遇到的容器格式；其余一律按 WAV 处理。
    static func mimeType(for format: String) -> String {
        switch format.lowercased() {
        case "mp3": return "audio/mpeg"
        case "ogg", "opus": return "audio/ogg"
        case "flac": return "audio/flac"
        case "m4a", "aac": return "audio/mp4"
        case "wav": return "audio/wav"
        default: return "audio/wav"
        }
    }
}

/// `og:url` / `og:image` 必须是绝对地址，所以站点基址得有一个可靠来源。
///
/// 优先环境变量 `PUBLIC_BASE_URL`（反代后面拿到的 Host 未必是对外域名），
/// 缺省时按请求头推导，只用于本地开发和自建部署。
enum PublicBaseURL {

    static func resolve(req: Request, environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
        if let configured = normalized(environment["PUBLIC_BASE_URL"]) {
            return configured
        }

        let scheme = normalized(req.headers.first(name: "X-Forwarded-Proto"))
            ?? (req.application.http.server.configuration.tlsConfiguration == nil ? "http" : "https")
        let host = normalized(req.headers.first(name: .host)) ?? "localhost"
        return "\(scheme)://\(host)"
    }

    /// 去掉尾部斜杠：调用方统一用 `base + "/path"` 拼接。
    private static func normalized(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
    }
}
