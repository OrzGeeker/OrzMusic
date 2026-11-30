import Foundation
import Testing
@testable import OrzMusicCore

/// DTO 口径来自线上真实响应（2026-11 快照）。后端加字段/缺字段时不能崩。
struct ModelsDecodingTests {

    private let decoder = JSONDecoder()

    @Test func `Page decoding with real song payload`() throws {
        let json = """
        {
          "items": [
            {
              "fileFormat": "mod",
              "title": "Car Mechanic Simulator 2015 1.0.3.4 +2",
              "fileSize": 15630,
              "rawUrl": "/api/songs/72733BE6-5045-4BC6-A57B-E88391D8140A/raw",
              "artist": {"name": "UPLiNK", "songCount": 0, "id": "944CD468-634C-4E0E-87FF-B7A3C036EA92"},
              "duration": 76.80000000000139,
              "streamUrl": "/api/songs/72733BE6-5045-4BC6-A57B-E88391D8140A/stream",
              "id": "72733BE6-5045-4BC6-A57B-E88391D8140A",
              "playStrategy": "wasmDecode"
            }
          ],
          "metadata": {"page": 1, "per": 2, "total": 5533}
        }
        """.data(using: .utf8)!

        let page = try decoder.decode(Page<Song>.self, from: json)
        #expect(page.items.count == 1)
        #expect(page.metadata.total == 5533)
        #expect(page.metadata.per == 2)

        let song = try #require(page.items.first)
        #expect(song.title == "Car Mechanic Simulator 2015 1.0.3.4 +2")
        #expect(song.artistName == "UPLiNK")
        #expect(song.fileFormat == "mod")
        #expect(song.fileSize == 15630)
        #expect(song.strategy == .wasmDecode)
        #expect(song.durationText == "1:16")
        #expect(song.sizeText == "15 KB")
    }

    @Test func `Song decoding tolerates missing and unknown fields`() throws {
        let json = """
        {"id":"x","title":"t","fileFormat":"mp3","unknownFutureField":true}
        """.data(using: .utf8)!

        let song = try decoder.decode(Song.self, from: json)
        #expect(song.id == "x")
        #expect(song.fileSize == 0)
        #expect(song.duration == nil)
        #expect(song.artistName == "未知艺术家")
        #expect(song.durationText == "--:--")
        #expect(song.sizeText == "0 B")
        // 后端没给 playStrategy 时与 Android 一致，回落到 serverDecode。
        #expect(song.strategy == .serverDecode)
    }

    @Test func `Zero duration is rendered as placeholder`() {
        #expect(Song(id: "x", duration: 0).durationText == "--:--")
        #expect(Song(id: "x", duration: 8.4).durationText == "0:08")
    }

    @Test func `Size formatting`() {
        #expect(Song(id: "x", fileSize: 512).sizeText == "512 B")
        #expect(Song(id: "x", fileSize: 2048).sizeText == "2 KB")
        #expect(Song(id: "x", fileSize: 1_572_864).sizeText == "1.5 MB")
    }

    @Test func `Stats and health decoding`() throws {
        let statsJSON = """
        {"totalFileSize":793336530,"totalPlaylists":0,"totalSongs":5533,"totalArtists":713,"totalAlbums":0}
        """.data(using: .utf8)!
        let stats = try decoder.decode(Stats.self, from: statsJSON)
        #expect(stats.totalSongs == 5533)
        #expect(stats.totalFileSize == 793_336_530)

        let healthJSON = """
        {"status":"ready","database":"healthy","version":"0.0.12","cas":"healthy","adminApi":"enabled","commit":"4b395936"}
        """.data(using: .utf8)!
        let health = try decoder.decode(Health.self, from: healthJSON)
        #expect(health.isReady)
        #expect(health.version == "0.0.12")
        #expect(health.adminApi == "enabled")
    }

    @Test func `Format and playlist decoding`() throws {
        let formats = try decoder.decode(
            FormatSummary.self,
            from: #"{"total":5533,"formats":[{"count":63,"format":"ahx"},{"count":1093,"format":"mod"}]}"#
                .data(using: .utf8)!
        )
        #expect(formats.formats.count == 2)
        #expect(formats.formats[1].format == "mod")
        #expect(formats.formats[1].count == 1093)

        let playlists = try decoder.decode(
            [Playlist].self,
            from: #"[{"id":"p1","name":"队列","songCount":2,"songs":[{"id":"s1","title":"t"}]}]"#
                .data(using: .utf8)!
        )
        #expect(playlists.first?.songs?.count == 1)
        #expect(playlists.first?.songCount == 2)
    }

    @Test func `Song location decoding`() throws {
        let location = try decoder.decode(
            SongLocation.self,
            from: #"{"songId":"s1","index":37,"page":4,"per":10}"#.data(using: .utf8)!
        )
        #expect(location.index == 37)
        #expect(location.page == 4)
        #expect(location.per == 10)
    }

    @Test func `Playlist draft encodes camel case`() throws {
        let data = try JSONEncoder().encode(
            PlaylistDraft(name: "队列", description: nil, songIds: ["a", "b"])
        )
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["name"] as? String == "队列")
        #expect(object["songIds"] as? [String] == ["a", "b"])
    }
}
