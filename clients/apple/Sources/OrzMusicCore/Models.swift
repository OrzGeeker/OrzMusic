import Foundation

/// OrzMusic 后端（Vapor）的响应模型。
///
/// 口径来源：`OrzGeeker/OrzMusic` 的 `Sources/App/Models/DTOs/` 与线上
/// `GET /api/openapi.json`。字段名与后端一致（camelCase），全部带默认值：
/// 后端加字段或旧字段缺失时，客户端不应被直接打挂。
///
/// 与 Android `core/model/Models.kt` 一一对应 —— 两边改动要一起改。
public struct Page<Item: Codable & Sendable>: Codable, Sendable {
    public var items: [Item]
    public var metadata: PageMeta

    public init(items: [Item] = [], metadata: PageMeta = PageMeta()) {
        self.items = items
        self.metadata = metadata
    }

    private enum CodingKeys: String, CodingKey {
        case items
        case metadata
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
        metadata = try c.decodeIfPresent(PageMeta.self, forKey: .metadata) ?? PageMeta()
    }
}

public struct PageMeta: Codable, Sendable {
    public var page: Int
    public var per: Int
    public var total: Int

    public init(page: Int = 1, per: Int = 50, total: Int = 0) {
        self.page = page
        self.per = per
        self.total = total
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        page = try c.decodeIfPresent(Int.self, forKey: .page) ?? 1
        per = try c.decodeIfPresent(Int.self, forKey: .per) ?? 50
        total = try c.decodeIfPresent(Int.self, forKey: .total) ?? 0
    }
}

public struct Stats: Codable, Sendable {
    public var totalSongs: Int
    public var totalArtists: Int
    public var totalAlbums: Int
    public var totalPlaylists: Int
    public var totalFileSize: Int64

    public init(
        totalSongs: Int = 0,
        totalArtists: Int = 0,
        totalAlbums: Int = 0,
        totalPlaylists: Int = 0,
        totalFileSize: Int64 = 0
    ) {
        self.totalSongs = totalSongs
        self.totalArtists = totalArtists
        self.totalAlbums = totalAlbums
        self.totalPlaylists = totalPlaylists
        self.totalFileSize = totalFileSize
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalSongs = try c.decodeIfPresent(Int.self, forKey: .totalSongs) ?? 0
        totalArtists = try c.decodeIfPresent(Int.self, forKey: .totalArtists) ?? 0
        totalAlbums = try c.decodeIfPresent(Int.self, forKey: .totalAlbums) ?? 0
        totalPlaylists = try c.decodeIfPresent(Int.self, forKey: .totalPlaylists) ?? 0
        totalFileSize = try c.decodeIfPresent(Int64.self, forKey: .totalFileSize) ?? 0
    }
}

public struct FormatSummary: Codable, Sendable {
    public var total: Int
    public var formats: [FormatCount]

    public init(total: Int = 0, formats: [FormatCount] = []) {
        self.total = total
        self.formats = formats
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        total = try c.decodeIfPresent(Int.self, forKey: .total) ?? 0
        formats = try c.decodeIfPresent([FormatCount].self, forKey: .formats) ?? []
    }
}

public struct FormatCount: Codable, Hashable, Sendable {
    public var format: String
    public var count: Int
    /// 服务端给的分组（`/api/songs/formats` 的新字段）。老服务端没有 → nil，
    /// 客户端回退到本地 `FormatCatalog` 的静态分组。
    public var group: String?

    public init(format: String = "", count: Int = 0, group: String? = nil) {
        self.format = format
        self.count = count
        self.group = group
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(String.self, forKey: .format) ?? ""
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 0
    }
}

public struct Song: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var artist: Artist?
    public var album: Album?
    public var fileFormat: String
    /// CAS content hash. Empty when talking to an older server; clients then
    /// fall back to `id` for cache keys.
    public var sha256: String
    public var fileSize: Int64
    public var duration: Double?
    public var streamUrl: String
    public var rawUrl: String
    public var playStrategy: String

    public init(
        id: String = "",
        title: String = "",
        artist: Artist? = nil,
        album: Album? = nil,
        fileFormat: String = "",
        sha256: String = "",
        fileSize: Int64 = 0,
        duration: Double? = nil,
        streamUrl: String = "",
        rawUrl: String = "",
        playStrategy: String = "serverDecode"
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.fileFormat = fileFormat
        self.sha256 = sha256
        self.fileSize = fileSize
        self.duration = duration
        self.streamUrl = streamUrl
        self.rawUrl = rawUrl
        self.playStrategy = playStrategy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        artist = try c.decodeIfPresent(Artist.self, forKey: .artist)
        album = try c.decodeIfPresent(Album.self, forKey: .album)
        fileFormat = try c.decodeIfPresent(String.self, forKey: .fileFormat) ?? ""
        sha256 = try c.decodeIfPresent(String.self, forKey: .sha256) ?? ""
        fileSize = try c.decodeIfPresent(Int64.self, forKey: .fileSize) ?? 0
        duration = try c.decodeIfPresent(Double.self, forKey: .duration)
        streamUrl = try c.decodeIfPresent(String.self, forKey: .streamUrl) ?? ""
        rawUrl = try c.decodeIfPresent(String.self, forKey: .rawUrl) ?? ""
        playStrategy = try c.decodeIfPresent(String.self, forKey: .playStrategy) ?? "serverDecode"
    }

    public var artistName: String {
        let name = artist?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "未知艺术家" : name
    }

    /// `m:ss`；未知/为零时显示 `--:--`，与 Android 端一致。
    public var durationText: String {
        guard let seconds = duration, seconds > 0 else { return "--:--" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    public var sizeText: String {
        if fileSize >= 1_048_576 {
            return String(format: "%.1f MB", Double(fileSize) / 1_048_576.0)
        }
        if fileSize >= 1024 {
            return String(format: "%d KB", fileSize / 1024)
        }
        return "\(fileSize) B"
    }
}

public struct Artist: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var description: String?
    public var songCount: Int

    public init(id: String = "", name: String = "", description: String? = nil, songCount: Int = 0) {
        self.id = id
        self.name = name
        self.description = description
        self.songCount = songCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description)
        songCount = try c.decodeIfPresent(Int.self, forKey: .songCount) ?? 0
    }
}

public struct Album: Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var year: Int?
    public var artworkUrl: String?
    public var artist: Artist?
    public var songCount: Int?

    public init(
        id: String = "",
        title: String = "",
        year: Int? = nil,
        artworkUrl: String? = nil,
        artist: Artist? = nil,
        songCount: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.year = year
        self.artworkUrl = artworkUrl
        self.artist = artist
        self.songCount = songCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        year = try c.decodeIfPresent(Int.self, forKey: .year)
        artworkUrl = try c.decodeIfPresent(String.self, forKey: .artworkUrl)
        artist = try c.decodeIfPresent(Artist.self, forKey: .artist)
        songCount = try c.decodeIfPresent(Int.self, forKey: .songCount)
    }
}

public struct Playlist: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var description: String?
    public var songCount: Int?
    public var songs: [Song]?

    public init(
        id: String = "",
        name: String = "",
        description: String? = nil,
        songCount: Int? = nil,
        songs: [Song]? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.songCount = songCount
        self.songs = songs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description)
        songCount = try c.decodeIfPresent(Int.self, forKey: .songCount)
        songs = try c.decodeIfPresent([Song].self, forKey: .songs)
    }
}

public struct Health: Codable, Sendable {
    public var status: String
    public var version: String
    public var commit: String
    public var database: String
    public var cas: String
    public var adminApi: String

    public init(
        status: String = "",
        version: String = "",
        commit: String = "",
        database: String = "",
        cas: String = "",
        adminApi: String = ""
    ) {
        self.status = status
        self.version = version
        self.commit = commit
        self.database = database
        self.cas = cas
        self.adminApi = adminApi
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? ""
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? ""
        commit = try c.decodeIfPresent(String.self, forKey: .commit) ?? ""
        database = try c.decodeIfPresent(String.self, forKey: .database) ?? ""
        cas = try c.decodeIfPresent(String.self, forKey: .cas) ?? ""
        adminApi = try c.decodeIfPresent(String.self, forKey: .adminApi) ?? ""
    }

    public var isReady: Bool { status.lowercased() == "ready" }
}

/// `GET /api/songs/{id}/location?per=`。
///
/// 网页端的「定位当前曲目」依赖它：先拿默认排序里的页码，再加载那一页。
/// `index` 是零基位置，`page` 是一基页码。
public struct SongLocation: Codable, Sendable {
    public var songId: String
    public var index: Int
    public var page: Int
    public var per: Int

    public init(songId: String = "", index: Int = 0, page: Int = 1, per: Int = 50) {
        self.songId = songId
        self.index = index
        self.page = page
        self.per = per
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        songId = try c.decodeIfPresent(String.self, forKey: .songId) ?? ""
        index = try c.decodeIfPresent(Int.self, forKey: .index) ?? 0
        page = try c.decodeIfPresent(Int.self, forKey: .page) ?? 1
        per = try c.decodeIfPresent(Int.self, forKey: .per) ?? 50
    }
}

/// `POST /api/playlists` 请求体。
public struct PlaylistDraft: Codable, Sendable {
    public var name: String
    public var description: String?
    public var songIds: [String]

    public init(name: String, description: String? = nil, songIds: [String] = []) {
        self.name = name
        self.description = description
        self.songIds = songIds
    }
}
