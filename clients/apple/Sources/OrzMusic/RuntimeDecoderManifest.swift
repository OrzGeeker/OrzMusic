import OrzMusicCore
import OrzMusicNative

/// Apple 端的运行时解码能力：直接来自 `OrzAudioCore` 的 C ABI（v1.4.0 apple-full）。
///
/// 清单仍由 Core 的 `DecoderManifest` 描述 profile；这里报告的是当前二进制
/// **实际编进来的**格式（23 个 full）。两者不一致时以运行时为准，避免播错。
struct RuntimeDecoderManifest: DecoderManifestSource {
    static let shared = RuntimeDecoderManifest()

    var formats: [DecoderFormat] { NativeDecoderSupport.formats }

    func supports(format: String) -> Bool {
        NativeDecoderSupport.supports(format: format)
    }

    var summary: String {
        NativeDecoderSupport.summary
    }
}
