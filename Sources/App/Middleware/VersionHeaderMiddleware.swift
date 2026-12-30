import Vapor

/// 给所有 HTTP 响应加当前服务端版本头，方便区分线上/预发实例或排查缓存：
///
///     curl -sI https://music.jokerhub.cn/ | grep -i x-orzmusic
///     X-OrzMusic-Version: 0.3.1
///     X-OrzMusic-Commit: <GIT_COMMIT>（配置了才输出）
struct VersionHeaderMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let response = try await next.respond(to: request)
        response.headers.replaceOrAdd(name: "X-OrzMusic-Version", value: AppVersion.current)
        if let commit = Environment.get("GIT_COMMIT")?
            .trimmingCharacters(in: .whitespacesAndNewlines), !commit.isEmpty {
            response.headers.replaceOrAdd(name: "X-OrzMusic-Commit", value: commit)
        }
        return response
    }
}
