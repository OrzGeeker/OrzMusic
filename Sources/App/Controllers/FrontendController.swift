import Vapor

struct FrontendController: RouteCollection {

    func boot(routes: any RoutesBuilder) throws {
        routes.get(use: index)
    }

    /// GET / — 前端播放页面
    @Sendable
    func index(req: Request) async throws -> View {
        struct Context: Encodable {
            let playbackDiagnosticsEnabled: Bool
            /// 备案号 / 源码地址；三项都没配时模板不输出任何合规内容。
            let compliance: SiteCompliance
        }
        return try await req.view.render("player", Context(
            playbackDiagnosticsEnabled: Environment.get("PLAYBACK_DIAGNOSTICS_ENABLED") == "true",
            compliance: SiteCompliance.resolve()
        ))
    }
}
