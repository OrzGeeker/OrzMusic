import Vapor

/// 安全响应头（WEB-07）。HSTS 只在 HTTPS 请求上输出（含反向代理转发的
/// `X-Forwarded-Proto: https`）；80→443 跳转由反向代理负责，
/// 配置示例见 `Docs/deployment.md`。
struct SecurityHeadersMiddleware: AsyncMiddleware {
    static let defaultHSTS = "max-age=31536000; includeSubDomains"

    private let hstsValue: String

    init(hstsValue: String = SecurityHeadersMiddleware.defaultHSTS) {
        self.hstsValue = hstsValue
    }

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let response = try await next.respond(to: request)
        if Self.isHTTPS(request) {
            response.headers.replaceOrAdd(name: "Strict-Transport-Security", value: hstsValue)
        }
        return response
    }

    static func isHTTPS(_ request: Request) -> Bool {
        if let proto = request.headers.first(name: "X-Forwarded-Proto")?
            .split(separator: ",").first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
            return proto == "https"
        }
        return request.application.http.server.configuration.tlsConfiguration != nil
    }
}
