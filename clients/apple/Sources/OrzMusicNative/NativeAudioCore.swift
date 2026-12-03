import Foundation
import OrzAudioCore
import OrzMusicCore

/// 运行时解码能力：直接读 `OrzAudioCore` 的 C ABI，而不是复制一份 decoder 清单。
///
/// v1.4.0 的 apple-full XCFramework 含 iOS device / simulator / macOS 三个静态切片，
/// 23 个格式与清单一致。profile / cacheNamespace 从 `orz_build_info()` 读取。
public enum NativeDecoderSupport {
    public struct BuildInfo: Sendable {
        public let sdk: String
        public let version: String
        public let profile: String
        public let cacheNamespace: String
        public let fingerprint: String
    }

    public static let buildInfo: BuildInfo = {
        guard let raw = orz_build_info(),
              let data = String(cString: raw).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return BuildInfo(
                sdk: "OrzAudioCore",
                version: "unknown",
                profile: "unknown",
                cacheNamespace: "orzaudio-unknown",
                fingerprint: "orzaudio-unknown"
            )
        }
        let fingerprint = object["fingerprint"] as? String ?? "orzaudio-unknown"
        return BuildInfo(
            sdk: object["sdk"] as? String ?? "OrzAudioCore",
            version: object["version"] as? String ?? "unknown",
            profile: object["profile"] as? String ?? "unknown",
            cacheNamespace: object["cacheNamespace"] as? String ?? fingerprint,
            fingerprint: fingerprint
        )
    }()

    /// 运行时真实可用的格式（C ABI 报告），不是编译期清单。
    public static let formats: [DecoderFormat] = {
        (0..<orz_get_format_count()).compactMap { index in
            var value = orz_format_info()
            value.struct_size = UInt32(MemoryLayout<orz_format_info>.size)
            value.abi_version = orz_abi_version()
            guard orz_get_format_info(index, &value) == ORZ_OK,
                  let idPointer = value.format_id,
                  let namePointer = value.display_name
            else { return nil }

            let id = String(cString: idPointer).lowercased()
            let name = String(cString: namePointer)
            if let known = DecoderManifest.formats.first(where: { $0.id == id }) {
                return known
            }
            let category = value.category.map { String(cString: $0) } ?? ""
            let group: String
            switch category {
            case "module": group = "modules"
            case "console": group = "retro"
            case "synth": group = "synth"
            default: group = "other"
            }
            return DecoderFormat(id: id, label: name, group: group)
        }
    }()

    public static let supportedIds = Set(formats.map(\.id))

    public static func supports(format: String) -> Bool {
        supportedIds.contains(format.lowercased())
    }

    public static var summary: String {
        "\(buildInfo.sdk) \(buildInfo.version) \(buildInfo.profile) · \(formats.count) 格式"
    }
}

public enum NativeDecodeError: LocalizedError {
    case status(Int32, String)
    case invalidData
    case http(Int)
    case emptyStream

    public var errorDescription: String? {
        switch self {
        case let .status(code, message): return "OrzAudioCore 错误 \(code)：\(message)"
        case .invalidData: return "输入数据为空或格式无法识别"
        case let .http(status): return "下载原始文件失败：HTTP \(status)"
        case .emptyStream: return "解码器没有输出任何 PCM"
        }
    }
}

/// 一个解码句柄，串行渲染；输入字节在 create 返回后即可释放（SDK 自己持有）。
public final class OrzNativeDecoder {
    public struct StreamInfo: Sendable {
        public let sampleRate: Int
        public let channels: Int
        public let duration: Double
        public let capabilities: UInt32
        public let subsongCount: Int
        public let formatID: String

        /// Native seek or the SDK's render-forward fallback (ABI 1.1).
        public var supportsNativeSeek: Bool { capabilities & UInt32(ORZ_CAP_SEEK.rawValue) != 0 }
        public var supportsFastForwardSeek: Bool { capabilities & UInt32(ORZ_CAP_SEEK_FAST_FORWARD.rawValue) != 0 }
        public var supportsSeek: Bool { supportsNativeSeek || supportsFastForwardSeek }
    }

    private var handle: OpaquePointer?
    public let info: StreamInfo

    public init(data: Data, format: String) throws {
        guard !data.isEmpty else { throw NativeDecodeError.invalidData }

        var config = orz_decoder_config()
        config.struct_size = UInt32(MemoryLayout<orz_decoder_config>.size)
        config.abi_version = orz_abi_version()

        var created: OpaquePointer?
        let status = data.withUnsafeBytes { bytes in
            format.withCString { formatPointer in
                orz_decoder_create_memory(
                    bytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    bytes.count,
                    formatPointer,
                    &config,
                    &created
                )
            }
        }
        try Self.check(status)
        guard let created else {
            throw NativeDecodeError.status(Int32(ORZ_ERROR_INTERNAL.rawValue), "缺少 decoder handle")
        }
        handle = created

        do {
            var value = orz_stream_info()
            value.struct_size = UInt32(MemoryLayout<orz_stream_info>.size)
            value.abi_version = orz_abi_version()
            try Self.check(orz_decoder_get_stream_info(created, &value))
            info = StreamInfo(
                sampleRate: Int(value.sample_rate),
                channels: Int(value.channels),
                duration: value.duration_seconds,
                capabilities: value.capabilities,
                subsongCount: Int(max(1, value.subsong_count)),
                formatID: value.format_id.map { String(cString: $0) } ?? format.lowercased()
            )
            guard info.sampleRate > 0, info.channels > 0 else {
                throw NativeDecodeError.emptyStream
            }
        } catch {
            orz_decoder_destroy_v1(created)
            handle = nil
            throw error
        }
    }

    deinit {
        if let handle { orz_decoder_destroy_v1(handle) }
    }

    /// 返回 interleaved float32；EOS 时返回空数组。
    ///
    /// 便利接口，每次调用会分配缓冲区。播放热路径用
    /// `render(into:maxFrames:)` 复用调用方内存。
    public func render(maxFrames: Int) throws -> [Float] {
        guard maxFrames > 0 else {
            throw NativeDecodeError.status(Int32(ORZ_ERROR_INVALID_ARGUMENT.rawValue), "无效的帧数")
        }
        var output = [Float](repeating: 0, count: maxFrames * info.channels)
        let rendered = try output.withUnsafeMutableBufferPointer { buffer in
            try render(into: buffer.baseAddress, maxFrames: maxFrames)
        }
        output.removeSubrange(rendered * info.channels..<output.count)
        return output
    }

    /// 渲染到调用方提供的 interleaved float32 缓冲区，返回帧数；EOS 返回 0。
    /// 缓冲区至少要有 `maxFrames * info.channels` 个 Float。
    @discardableResult
    public func render(into output: UnsafeMutablePointer<Float>?, maxFrames: Int) throws -> Int {
        guard let handle, let output, maxFrames > 0 else {
            throw NativeDecodeError.status(Int32(ORZ_ERROR_INVALID_ARGUMENT.rawValue), "无效的句柄或帧数")
        }
        var rendered: UInt32 = 0
        let status = orz_decoder_render_f32(handle, output, UInt32(clamping: maxFrames), &rendered)
        if status == ORZ_END_OF_STREAM { return 0 }
        try Self.check(status)
        return Int(rendered)
    }

    /// 子歌元数据（ABI 1.1）。标题指针只在句柄下一次调用前有效，这里立即拷贝。
    public func subsongs() -> [SubsongInfo] {
        guard let handle else { return [] }
        var result: [SubsongInfo] = []
        for index in 0..<max(1, info.subsongCount) {
            var value = orz_subsong_info()
            value.struct_size = UInt32(MemoryLayout<orz_subsong_info>.size)
            value.abi_version = orz_abi_version()
            guard orz_get_subsong_info(handle, UInt32(index), &value) == ORZ_OK else { continue }
            let title = value.title.map { String(cString: $0) }
            result.append(SubsongInfo(
                index: Int(value.index),
                title: (title?.isEmpty ?? true) ? nil : title,
                durationMs: value.duration_seconds > 0 ? Int(value.duration_seconds * 1000) : -1,
                isDefault: value.flags & UInt32(ORZ_SUBSONG_FLAG_DEFAULT) != 0
            ))
        }
        return result
    }

    public func seek(toMilliseconds milliseconds: UInt64) throws {
        guard let handle else { return }
        try Self.check(orz_decoder_seek(handle, milliseconds))
    }

    /// 取消只用于打断后台渲染；不持有锁，允许从其他线程调用。
    public func cancel() {
        if let handle { _ = orz_decoder_cancel(handle) }
    }

    private static func check(_ status: orz_status) throws {
        guard status == ORZ_OK else {
            throw NativeDecodeError.status(
                Int32(status.rawValue),
                String(cString: orz_status_message(status))
            )
        }
    }
}

/// 原始文件下载与本地缓存。流式解码只需要 raw 文件（通常几十 KB），
/// 不再生成整曲 WAV；cacheNamespace 仍用于诊断与未来 PCM 缓存扩展。
public enum NativePlayback {
    /// 下载（或命中缓存）原始文件。
    ///
    /// 走 `RawDownloadCoordinator` 合并并发请求：预热和真正的播放经常会同时要同一首，
    /// 不合并就会发两次请求（TV 上实测同一首 `it` 被下两次、各 ~500ms）。
    public static func download(song: Song, rawURL: String) async throws -> URL {
        let destination = try rawCacheURL(for: song)
        return try await RawDownloadCoordinator.shared.fetch(key: destination.path) {
            try await downloadUncoalesced(destination: destination, rawURL: rawURL)
        }
    }

    private static func downloadUncoalesced(destination: URL, rawURL: String) async throws -> URL {
        guard let url = URL(string: rawURL) else { throw NativeDecodeError.invalidData }

        let existingSize = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if FileManager.default.fileExists(atPath: destination.path), existingSize > 0 {
            return destination
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NativeDecodeError.http(http.statusCode)
        }
        try Task.checkCancellation()

        let temporary = destination.appendingPathExtension("part")
        try data.write(to: temporary, options: .atomic)
        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }

    public static func rawCacheURL(for song: Song) throws -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let components = CacheKey.rawPathComponents(
            song,
            fingerprint: NativeDecoderSupport.buildInfo.fingerprint
        ).map(Self.safe)
        var directory = base.appendingPathComponent("OrzMusic", isDirectory: true)
        for component in components.dropLast() {
            directory.appendPathComponent(component, isDirectory: true)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(components.last ?? "raw.bin")
    }

    private static func safe(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        return String(value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
    }
}
