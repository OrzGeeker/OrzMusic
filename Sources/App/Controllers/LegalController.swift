import Foundation
import Vapor

/// `/license`（WEB-02）与 `/privacy`（WEB-03）。
///
/// 内容来源（运行时从 `Resources/Legal/` 读，Docker 镜像里也有；源头文件由
/// `script/sync-legal.sh` 同步，`LegalControllerTests` 会检查两者一致）：
/// - `GPL-3.0.txt` ← `clients/android/LICENSE`
/// - `THIRD_PARTY_NOTICES.md` ← `clients/apple/THIRD_PARTY_NOTICES.md`
/// - `privacy-policy.md` ← `Docs/compliance/privacy-policy.md`
/// - `OrzAudioCore.version` ← `audio-core-sdk.lock.json` 的 tag
struct LegalController: RouteCollection {

    func boot(routes: any RoutesBuilder) throws {
        routes.get("license", use: license)
        routes.get("privacy", use: privacy)
    }

    struct Context: Encodable {
        let pageTitle: String
        let content: String
        let appVersion: String
    }

    @Sendable
    func license(req: Request) async throws -> View {
        let dir = req.application.directory.resourcesDirectory + "Legal/"
        let gpl = try read(dir + "GPL-3.0.txt")
        let notices = try read(dir + "THIRD_PARTY_NOTICES.md")
        let sdkTag = try read(dir + "OrzAudioCore.version").trimmingCharacters(in: .whitespacesAndNewlines)

        let version = AppVersion.current
        let tag = version == "development" ? "main" : "v\(version)"
        let appSource = "https://github.com/OrzGeeker/OrzMusic/tree/\(tag)"
        let sdkSource = "https://github.com/OrzGeeker/OrzAudioCore/tree/\(sdkTag)"

        let html = """
        <p>OrzMusic 的解码核心 <strong>OrzAudioCore</strong>（及其静态链接的第三方解码器）以
        <strong>GPL-3.0-or-later</strong> 分发；Web 端随页面提供的 WASM 解码器即属于该作品。
        服务端与 Web 前端代码本身以 Apache-2.0 分发。</p>
        <h2>对应源码</h2>
        <ul>
        <li>OrzMusic：<a href="\(appSource)" target="_blank" rel="noopener noreferrer">\(appSource)</a></li>
        <li>OrzAudioCore：<a href="\(sdkSource)" target="_blank" rel="noopener noreferrer">\(sdkSource)</a>（版本由仓库内 <code>audio-core-sdk.lock.json</code> 锁定）</li>
        <li>对应版本的完整源码在分发每个二进制时同步公开；构建方式见各仓库的 <code>README.md</code> / <code>script/</code>。</li>
        </ul>
        <h2>第三方组件</h2>
        \(MarkdownLite.render(notices))
        <h2>GNU General Public License v3.0 全文</h2>
        <pre class="legal-text">\(escape(gpl))</pre>
        """

        return try await req.view.render("legal", Context(
            pageTitle: "许可与源码",
            content: html,
            appVersion: AppVersion.current
        ))
    }

    @Sendable
    func privacy(req: Request) async throws -> View {
        let dir = req.application.directory.resourcesDirectory + "Legal/"
        let markdown = try read(dir + "privacy-policy.md")
        return try await req.view.render("legal", Context(
            pageTitle: "隐私政策",
            content: MarkdownLite.render(markdown),
            appVersion: AppVersion.current
        ))
    }

    private func read(_ path: String) throws -> String {
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
            // 资源缺失是部署/打包问题，502 让监控能看见
            throw Abort(.internalServerError, reason: "legal resource missing: \(path)")
        }
        return content
    }

    private func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
