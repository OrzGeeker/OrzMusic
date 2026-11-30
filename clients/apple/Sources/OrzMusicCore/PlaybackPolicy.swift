import Foundation

/// 播放路由 —— 与 Web 端 `OrzAudioPlayer.play(song)` 内部的策略选择同一职责。
///
/// 重要：策略选择**不属于 OrzAudioCore**。SDK 只负责解码；客户端根据
/// `playStrategy` + 本机实际可用的 decoder 决定走哪条路。
///
/// 语义是 **native-first**：服务端的 `serverDecode` 只是「本机解不了时的兜底」，
/// 不是硬命令 —— 本机编进了对应 decoder 就直接下原始文件本地解。
public enum PlaybackRoute: Equatable, Sendable {
    /// directFile，或本机解不了、需要服务端转码的 serverDecode。
    case remote(url: String)
    /// 本机有对应 decoder：下载 raw → 平台解码器 → 本地 PCM。
    case native(rawUrl: String)
    /// wasmDecode 且本机没编：回落到网页播放器。
    case unsupported(format: String)
}

public enum PlaybackPolicy {
    public static func route(
        song: Song,
        transport: OrzMusicTransport,
        manifest: DecoderManifestSource = DecoderManifest.shared
    ) -> PlaybackRoute {
        let local = manifest.supports(format: song.fileFormat)
        switch song.strategy {
        case .directFile:
            // 容器音频交给平台播放器；本地解码没有意义。
            return .remote(url: transport.absolute(song.streamUrl))

        case .serverDecode:
            // 服务端愿意转码，但本机能解就自己解。
            if local {
                let raw = song.rawUrl.isEmpty ? song.streamUrl : song.rawUrl
                return .native(rawUrl: transport.absolute(raw))
            }
            return .remote(url: transport.absolute(song.streamUrl))

        case .wasmDecode:
            // 服务端只给原始文件：必须本机解，否则只能引导到网页播放器。
            if local {
                let raw = song.rawUrl.isEmpty ? song.streamUrl : song.rawUrl
                return .native(rawUrl: transport.absolute(raw))
            }
            return .unsupported(format: song.fileFormat)
        }
    }
}
