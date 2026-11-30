import Foundation

/// 播放策略 —— 后端 `playStrategy` 的三种值。
///
/// - `directFile`：mp3/ogg/flac/m4a/aac、PCM WAV，服务端直接给原文件。
/// - `serverDecode`：sc68、压缩 WAV，服务端转成 PCM WAV 再给（本机有解码器时走 native-first）。
/// - `wasmDecode`：mod/xm/it/s3m/nsf/sid... 服务端**只给原始文件**，
///   浏览器在 WASM 里解码；原生客户端必须自带解码器。
public enum PlayStrategy: String, CaseIterable, Sendable {
    case directFile
    case serverDecode
    case wasmDecode

    public init(wire: String?) {
        self = PlayStrategy(rawValue: wire ?? "") ?? .serverDecode
    }

    public var wire: String { rawValue }
}

public extension Song {
    var strategy: PlayStrategy { PlayStrategy(wire: playStrategy) }
}
