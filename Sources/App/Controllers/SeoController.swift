import Fluent
import Vapor

/// `robots.txt` 与 `sitemap.xml`（WEB-09）。
struct SeoController: RouteCollection {

    func boot(routes: any RoutesBuilder) throws {
        routes.get("robots.txt", use: robots)
        routes.get("sitemap.xml", use: sitemap)
    }

    @Sendable
    func robots(req: Request) async throws -> Response {
        let base = PublicBaseURL.resolve(req: req)
        let body = """
        User-agent: *
        Allow: /
        Disallow: /api/admin
        Disallow: /api/diagnostics
        Sitemap: \(base)/sitemap.xml
        """
        return textResponse(body + "\n", contentType: "text/plain; charset=utf-8")
    }

    @Sendable
    func sitemap(req: Request) async throws -> Response {
        let base = PublicBaseURL.resolve(req: req)
        let songs = try await Song.query(on: req.db).all()
        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
        <url><loc>\(escape(base))/</loc></url>
        """
        for song in songs {
            guard let id = song.id?.uuidString else { continue }
            xml += "\n<url><loc>\(escape(base))/s/\(id)</loc></url>"
        }
        xml += "\n</urlset>"
        return textResponse(xml + "\n", contentType: "application/xml; charset=utf-8")
    }

    private func textResponse(_ body: String, contentType: String) -> Response {
        var headers = HTTPHeaders()
        headers.replaceOrAdd(name: .contentType, value: contentType)
        headers.replaceOrAdd(name: .cacheControl, value: "public, max-age=3600")
        return Response(status: .ok, headers: headers, body: .init(string: body))
    }

    private func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
