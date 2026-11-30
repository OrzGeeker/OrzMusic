import Foundation

public struct DecoderFormat: Hashable, Sendable {
    public let id: String
    public let label: String
    public let group: String

    public init(id: String, label: String, group: String) {
        self.id = id
        self.label = label
        self.group = group
    }
}

/// 「这台设备能解哪些格式」的来源。
///
/// 为什么不是直接用 `DecoderManifest`：清单是**编译期**产物（与 Android 共用
/// `decoder-profile.json` 的格式集合），而真正能不能解取决于**运行时加载的解码库**。
/// 两者可能不同步：SDK 升级后清单改了但二进制没更新、某次构建漏了 decoder、
/// 平台 ABI 不受支持等。
///
/// 所以 `OrzMusicCore` 只依赖这个接口；Apple 端在 `RuntimeDecoderManifest` 里
/// 用运行时探测结果（清单 ∩ 实际加载的 OrzAudioCore）实现它。
/// 纯单测可以直接用 `DecoderManifest.shared`。
public protocol DecoderManifestSource {
    var formats: [DecoderFormat] { get }
    func supports(format: String) -> Bool
    func label(format: String) -> String
}

public extension DecoderManifestSource {
    func label(format: String) -> String {
        formats.first(where: { $0.id == format.lowercased() })?.label ?? format.uppercased()
    }
}

/// 编译期清单：与 Android `core/playback/DecoderManifest.kt` 同一份 profile。
///
/// **它描述 SDK 提供的能力，不代表本机已接入。** Apple 端当前尚未链接
/// OrzAudioCore，所以 `RuntimeDecoderManifest` 返回空集合，`wasmDecode` 曲目
/// 会明确提示「本机解码器未接入」，而不是假装支持。
public struct DecoderManifest: DecoderManifestSource {
    public static let shared = DecoderManifest()

    public static let profile = "orzaudio-full"
    public static let sdkVersion = "OrzAudioCore 1.3.1"
    public static let libopenmptVersion = "0.8.0"

    /// 解码器指纹：进本地缓存键。升级 SDK 后旧缓存自动失效。
    public static let cacheNamespace = "orzaudio-1.3.1-full"

    public static let formats: [DecoderFormat] = [
        .init(id: "xm", label: "XM", group: "modules"),
        .init(id: "mod", label: "MOD", group: "modules"),
        .init(id: "it", label: "IT", group: "modules"),
        .init(id: "s3m", label: "S3M", group: "modules"),
        .init(id: "mo3", label: "MO3", group: "modules"),
        .init(id: "mtm", label: "MTM", group: "modules"),
        .init(id: "fc13", label: "FC 1.3", group: "modules"),
        .init(id: "fc14", label: "FC 1.4", group: "modules"),
        .init(id: "nsf", label: "NSF", group: "retro"),
        .init(id: "spc", label: "SPC", group: "retro"),
        .init(id: "sid", label: "SID", group: "retro"),
        .init(id: "sc68", label: "SC68", group: "retro"),
        .init(id: "ym", label: "YM", group: "retro"),
        .init(id: "sap", label: "SAP", group: "retro"),
        .init(id: "ahx", label: "AHX", group: "retro"),
        .init(id: "thx", label: "THX", group: "retro"),
        .init(id: "mid", label: "MIDI", group: "synth"),
        .init(id: "v2m", label: "V2M", group: "synth"),
        .init(id: "bp", label: "SoundMon BP", group: "synth"),
        .init(id: "rad", label: "RAD", group: "synth"),
        .init(id: "d00", label: "D00", group: "synth"),
        .init(id: "hsc", label: "HSC", group: "synth"),
        .init(id: "amd", label: "AMD", group: "synth"),
    ]

    public static let supportedIds: Set<String> = Set(formats.map(\.id))

    public init() {}

    public var formats: [DecoderFormat] { Self.formats }

    public func supports(format: String) -> Bool {
        Self.supportedIds.contains(format.lowercased())
    }
}
