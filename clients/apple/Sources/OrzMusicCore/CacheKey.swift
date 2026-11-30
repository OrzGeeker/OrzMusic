import Foundation

/// 本地缓存键。
///
/// 只有原始文件这一种键：Apple 端走流式解码，不落 WAV（与 Android 0.8.13
/// 之后的口径一致）。
///
/// 身份用 CAS 内容哈希 `sha256`，不是数据库 `id`：重新扫描、换 id、同 id 内容变化
/// 都不会复用旧文件。老服务端没有 `sha256` 时回退到 `id`。
/// `fingerprint` 来自 `orz_build_info()`：解码器修复/升级后旧 raw 自动失效，
/// 与服务端 PCM WAV 缓存（fingerprint + sha256）同一口径。
public enum CacheKey {
    public static func raw(_ song: Song, fingerprint: String = "") -> String {
        let format = song.fileFormat.lowercased()
        let suffix = format.isEmpty ? "bin" : format
        let identity = song.sha256.isEmpty ? song.id : song.sha256
        let namespace = fingerprint.isEmpty ? "" : "/\(fingerprint)"
        return "raw/\(identity)\(namespace).\(suffix)"
    }

    /// 拆分给文件系统落地用：`raw/<identity>/<fingerprint>.<format>`。
    public static func rawPathComponents(_ song: Song, fingerprint: String = "") -> [String] {
        let format = song.fileFormat.lowercased()
        let suffix = format.isEmpty ? "bin" : format
        let identity = song.sha256.isEmpty ? song.id : song.sha256
        let name = fingerprint.isEmpty ? suffix : "\(fingerprint).\(suffix)"
        return ["raw", identity, name]
    }
}
