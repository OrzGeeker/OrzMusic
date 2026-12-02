import Testing
@testable import OrzMusicCore

/// 与 Android `PlaybackPolicyTest.kt` 对齐的一致性用例。
/// 三条路由（remote / native / unsupported）是跨端播放语义的基线。
struct PlaybackPolicyTests {

    private final class StubTransport: OrzMusicTransport {
        let baseUrl = "https://music.example.com/"
        func updateBaseUrl(_ raw: String) {}
        func absolute(_ path: String) -> String { UrlResolver.resolve(baseUrl: baseUrl, path: path) }

        func stats() async throws -> Stats { throw StubError.unused }
        func health() async throws -> Health { throw StubError.unused }
        func formats() async throws -> FormatSummary { throw StubError.unused }
        func songs(page: Int, per: Int, format: String?, group: String?) async throws -> Page<Song> { throw StubError.unused }
        func search(query: String, format: String?, group: String?) async throws -> [Song] { throw StubError.unused }
        func artists(page: Int, per: Int) async throws -> Page<Artist> { throw StubError.unused }
        func artistSongs(artistId: String, page: Int, per: Int) async throws -> Page<Song> { throw StubError.unused }
        func albums(page: Int, per: Int) async throws -> Page<Album> { throw StubError.unused }
        func playlists() async throws -> [Playlist] { throw StubError.unused }
        func playlist(id: String) async throws -> Playlist { throw StubError.unused }
        func createPlaylist(_ draft: PlaylistDraft) async throws -> Playlist { throw StubError.unused }
        func deletePlaylist(id: String) async throws { throw StubError.unused }
        func songLocation(songId: String, per: Int) async throws -> SongLocation { throw StubError.unused }
    }

    private enum StubError: Error { case unused }

    private let transport = StubTransport()

    private func song(
        _ format: String,
        _ strategy: String,
        streamUrl: String = "/api/songs/1/stream",
        rawUrl: String = "/api/songs/1/raw"
    ) -> Song {
        Song(
            id: "1",
            title: "x",
            fileFormat: format,
            streamUrl: streamUrl,
            rawUrl: rawUrl,
            playStrategy: strategy
        )
    }

    @Test func `Direct file goes to remote stream`() {
        let route = PlaybackPolicy.route(song: song("mp3", "directFile"), transport: transport)
        #expect(route == .remote(url: "https://music.example.com/api/songs/1/stream"))
    }

    @Test func `Server decode falls back to remote when local decoder is missing`() {
        // 压缩 WAV 不在 decoder 清单里 —— 只能让服务端转码。
        let route = PlaybackPolicy.route(song: song("wav", "serverDecode"), transport: transport)
        #expect(route == .remote(url: "https://music.example.com/api/songs/1/stream"))
    }

    @Test func `Server decode goes native when local decoder is present`() {
        // native-first：本机能解 sc68 时不再让服务端转 WAV。
        let route = PlaybackPolicy.route(song: song("sc68", "serverDecode"), transport: transport)
        #expect(route == .native(rawUrl: "https://music.example.com/api/songs/1/raw"))
    }

    @Test func `Supported wasm format goes to native raw`() {
        let route = PlaybackPolicy.route(song: song("mod", "wasmDecode"), transport: transport)
        #expect(route == .native(rawUrl: "https://music.example.com/api/songs/1/raw"))
    }

    @Test func `Unsupported wasm format is reported`() {
        // vgm 不在 OrzAudioCore 的 decoder 清单里 —— 只能回落网页播放器。
        let route = PlaybackPolicy.route(song: song("vgm", "wasmDecode"), transport: transport)
        #expect(route == .unsupported(format: "vgm"))
    }

    @Test func `Missing raw URL falls back to stream URL`() {
        let route = PlaybackPolicy.route(
            song: song("mod", "wasmDecode", rawUrl: ""),
            transport: transport
        )
        #expect(route == .native(rawUrl: "https://music.example.com/api/songs/1/stream"))
    }

    @Test func `Manifest covers SDK profile`() {
        // 清单是「这个 SDK 版本提供哪些格式」，不是「本机能不能解」。
        #expect(DecoderManifest.shared.supports(format: "mod"))
        #expect(DecoderManifest.shared.supports(format: "XM"))
        #expect(DecoderManifest.shared.supports(format: "nsf"))
    }

    @Test func `Runtime manifest filters missing decoders`() {
        struct DeviceManifest: DecoderManifestSource {
            let installed: Set<String> = ["xm", "mod"]
            var formats: [DecoderFormat] {
                DecoderManifest.formats.filter { installed.contains($0.id) }
            }
            func supports(format: String) -> Bool { installed.contains(format.lowercased()) }
        }
        let device = DeviceManifest()

        #expect(
            PlaybackPolicy.route(song: song("mod", "wasmDecode"), transport: transport, manifest: device)
                == .native(rawUrl: "https://music.example.com/api/songs/1/raw")
        )
        #expect(
            PlaybackPolicy.route(song: song("nsf", "wasmDecode"), transport: transport, manifest: device)
                == .unsupported(format: "nsf")
        )
        // 本机没编解码器时，serverDecode 回落服务端转码。
        #expect(
            PlaybackPolicy.route(song: song("sc68", "serverDecode"), transport: transport, manifest: device)
                == .remote(url: "https://music.example.com/api/songs/1/stream")
        )
    }
}
