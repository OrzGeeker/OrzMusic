import Foundation

/// 平台无关的 OrzMusic HTTP 契约。
///
/// Apple 用 `URLSession` 实现，Android 用 Retrofit；模型与调用形态保持一致。
/// API 的单一事实来源是后端 `GET /api/openapi.json`，客户端细节见各端 `docs/`。
public protocol OrzMusicTransport: AnyObject {
    var baseUrl: String { get }

    /// 用户输入的地址可能是不带 scheme 的裸域名；实现方负责归一化。
    func updateBaseUrl(_ raw: String)

    /// 后端返回的 `streamUrl` / `rawUrl` 是 `/api/...` 相对路径，统一在这里拼绝对地址。
    func absolute(_ path: String) -> String

    func stats() async throws -> Stats
    func health() async throws -> Health
    func formats() async throws -> FormatSummary

    /// - Parameters:
    ///   - format: 单个格式（`xm` / `mp3` …），最具体的筛选。
    ///   - group: 浏览分组（`modules` / `retro` / `synth` / `standard`）。
    ///     与 `format` 互斥：两者都给时服务端以 `format` 为准。
    func songs(page: Int, per: Int, format: String?, group: String?) async throws -> Page<Song>
    func search(query: String, format: String?, group: String?) async throws -> [Song]

    func artists(page: Int, per: Int) async throws -> Page<Artist>
    func artistSongs(artistId: String, page: Int, per: Int) async throws -> Page<Song>
    func albums(page: Int, per: Int) async throws -> Page<Album>

    func playlists() async throws -> [Playlist]
    func playlist(id: String) async throws -> Playlist
    func createPlaylist(_ draft: PlaylistDraft) async throws -> Playlist
    func deletePlaylist(id: String) async throws

    /// 当前曲目在默认排序中的位置；用于「定位当前曲目」。
    func songLocation(songId: String, per: Int) async throws -> SongLocation
}

public extension OrzMusicTransport {
    func songs(page: Int, format: String? = nil, group: String? = nil) async throws -> Page<Song> {
        try await songs(page: page, per: 50, format: format, group: group)
    }
}
