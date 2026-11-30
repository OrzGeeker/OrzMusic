import Foundation

/// 本地缓存键。
///
/// 只有原始文件这一种键：Apple 端后续走流式解码，不落 WAV（与 Android 0.8.13
/// 之后的口径一致）。服务端仍把 `orz_build_info()` fingerprint 写进 PCM 缓存键，
/// 两者互不影响。
public enum CacheKey {
    public static func raw(_ song: Song) -> String {
        let format = song.fileFormat.lowercased()
        return "raw/\(song.id).\(format.isEmpty ? "bin" : format)"
    }
}
