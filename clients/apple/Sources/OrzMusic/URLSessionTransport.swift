import Foundation
import OrzMusicCore

enum TransportError: LocalizedError {
    case badURL(String)
    case http(status: Int, body: String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case let .badURL(path):
            return "服务器地址无法解析：\(path)"
        case let .http(status, body):
            let snippet = body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)
            return "HTTP \(status)\(snippet.isEmpty ? "" : "：\(snippet)")"
        case let .decoding(message):
            return "响应解析失败：\(message)"
        }
    }
}

/// `URLSession` 实现。与 Android 的 Retrofit 实现一一对应：
/// 只做 HTTP + JSON，不缓存、不排队、不决定播放策略。
final class URLSessionTransport: OrzMusicTransport {
    static let defaultServerURL = "https://music.jokerhub.cn"

    private(set) var baseUrl: String
    private let fallback: String
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(baseUrl: String = URLSessionTransport.defaultServerURL, session: URLSession = .shared) {
        fallback = URLSessionTransport.defaultServerURL
        self.session = session
        self.baseUrl = UrlResolver.normalizeBaseUrl(baseUrl, fallback: fallback)
    }

    func updateBaseUrl(_ raw: String) {
        baseUrl = UrlResolver.normalizeBaseUrl(raw, fallback: fallback)
    }

    func absolute(_ path: String) -> String {
        UrlResolver.resolve(baseUrl: baseUrl, path: path)
    }

    // MARK: - API

    func stats() async throws -> Stats {
        try await get("api/stats")
    }

    func health() async throws -> Health {
        try await get("api/health")
    }

    func formats() async throws -> FormatSummary {
        try await get("api/songs/formats")
    }

    func songs(page: Int, per: Int, format: String?, group: String?) async throws -> Page<Song> {
        var query = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per", value: String(per)),
        ]
        if let format, !format.isEmpty {
            query.append(URLQueryItem(name: "format", value: format))
        } else if let group, !group.isEmpty {
            // 服务端在 format 存在时忽略 group，这里显式二选一，避免以后改服务端时
            // 两个参数都发出去、行为变成"看起来用 group 其实用的是 format"。
            query.append(URLQueryItem(name: "group", value: group))
        }
        return try await get("api/songs", query: query)
    }

    func search(query: String, format: String?, group: String?) async throws -> [Song] {
        var items = [URLQueryItem(name: "q", value: query)]
        if let format, !format.isEmpty {
            items.append(URLQueryItem(name: "format", value: format))
        } else if let group, !group.isEmpty {
            items.append(URLQueryItem(name: "group", value: group))
        }
        return try await get("api/songs/search", query: items)
    }

    func artists(page: Int, per: Int) async throws -> Page<Artist> {
        try await get("api/artists", query: [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per", value: String(per)),
        ])
    }

    func artistSongs(artistId: String, page: Int, per: Int) async throws -> Page<Song> {
        try await get("api/artists/\(artistId)/songs", query: [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per", value: String(per)),
        ])
    }

    func albums(page: Int, per: Int) async throws -> Page<Album> {
        try await get("api/albums", query: [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per", value: String(per)),
        ])
    }

    func playlists() async throws -> [Playlist] {
        try await get("api/playlists")
    }

    func playlist(id: String) async throws -> Playlist {
        try await get("api/playlists/\(id)")
    }

    func createPlaylist(_ draft: PlaylistDraft) async throws -> Playlist {
        let body = try encoder.encode(draft)
        return try await send(method: "POST", path: "api/playlists", query: [], body: body)
    }

    func deletePlaylist(id: String) async throws {
        try await sendVoid(method: "DELETE", path: "api/playlists/\(id)")
    }

    func songLocation(songId: String, per: Int) async throws -> SongLocation {
        try await get("api/songs/\(songId)/location", query: [
            URLQueryItem(name: "per", value: String(per)),
        ])
    }

    // MARK: - HTTP

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try await send(method: "GET", path: path, query: query, body: nil)
    }

    private func send<T: Decodable>(
        method: String,
        path: String,
        query: [URLQueryItem],
        body: Data?
    ) async throws -> T {
        let data = try await perform(method: method, path: path, query: query, body: body)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw TransportError.decoding(error.localizedDescription)
        }
    }

    private func sendVoid(method: String, path: String) async throws {
        _ = try await perform(method: method, path: path, query: [], body: nil)
    }

    private func perform(
        method: String,
        path: String,
        query: [URLQueryItem],
        body: Data?
    ) async throws -> Data {
        guard var components = URLComponents(string: absolute(path)) else {
            throw TransportError.badURL(path)
        }
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw TransportError.badURL(path)
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("OrzMusic-Apple", forHTTPHeaderField: "User-Agent")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TransportError.http(status: -1, body: "no HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw TransportError.http(
                status: http.statusCode,
                body: String(data: data, encoding: .utf8) ?? ""
            )
        }
        return data
    }
}

/// 设置页的「测试连接」：用临时 transport 探测，不改变当前连接。
extension URLSessionTransport {
    static func probe(_ raw: String) async throws -> Health {
        let transport = URLSessionTransport(baseUrl: raw)
        return try await transport.health()
    }
}
