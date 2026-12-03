import Foundation
import Vapor
import Fluent
import OrzAudioKit
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// 音乐文件扫描服务（CAS 版）
///
/// 负责：
/// 1. 扫描配置的源目录，识别所有支持的音频格式
/// 2. 通过 MusicImportService 导入、去重并创建 Song
public struct MusicScannerService {

    /// 单条失败明细：一次扫描后不用再数 fd 也能判断失败原因。
    public struct ScanFailureSample: Content, Sendable {
        /// 相对 `SCAN_ROOT` 的路径
        public let path: String
        /// 归一化后的原因分类，与 `failedReasons` 的 key 一致
        public let reason: String
        /// 原始错误描述
        public let error: String

        public init(path: String, reason: String, error: String) {
            self.path = path
            self.reason = reason
            self.error = error
        }
    }

    public struct ScanResult: Content {
        public let totalScanned: Int
        public let songsCreated: Int
        public let duplicatesSkipped: Int
        public let failedFiles: Int
        public let elapsed: String
        /// 失败原因分类 → 次数，例如 `{"too_many_open_files": 5085}`。
        /// 旧版只给 `failedFiles` 总数，fd 耗尽的静默失败完全看不出来（issue #125）。
        public let failedReasons: [String: Int]
        /// 前 `failureSampleLimit` 条失败明细，便于直接判断是「格式不支持」还是「资源耗尽」。
        public let failedSamples: [ScanFailureSample]

        public init(
            totalScanned: Int,
            songsCreated: Int,
            duplicatesSkipped: Int,
            failedFiles: Int,
            elapsed: String,
            failedReasons: [String: Int] = [:],
            failedSamples: [ScanFailureSample] = []
        ) {
            self.totalScanned = totalScanned
            self.songsCreated = songsCreated
            self.duplicatesSkipped = duplicatesSkipped
            self.failedFiles = failedFiles
            self.elapsed = elapsed
            self.failedReasons = failedReasons
            self.failedSamples = failedSamples
        }
    }

    /// 扫描结果里最多带多少条失败明细（完整明细请查服务端日志）。
    static let failureSampleLimit = 10

    private let sourceRoot: String
    private let importer: MusicImportService
    private let fileManager = FileManager.default
    private let snapshotDidCopy: (@Sendable (URL) -> Void)?
    private let logger: Logger?

    public init(sourceRoot: String, cas: CasStorageService, db: any Database, logger: Logger? = nil) {
        self.init(sourceRoot: sourceRoot, cas: cas, db: db, snapshotDidCopy: nil, logger: logger)
    }

    init(
        sourceRoot: String,
        cas: CasStorageService,
        db: any Database,
        snapshotDidCopy: (@Sendable (URL) -> Void)?,
        logger: Logger? = nil
    ) {
        self.sourceRoot = sourceRoot
        self.importer = MusicImportService(cas: cas, db: db)
        self.snapshotDidCopy = snapshotDidCopy
        self.logger = logger
    }

    /// 执行全量扫描
    public func scan() async throws -> ScanResult {
        let start = Date()
        var totalScanned = 0
        var songsCreated = 0
        var duplicatesSkipped = 0
        var failedFiles = 0
        var failedReasons: [String: Int] = [:]
        var failedSamples: [ScanFailureSample] = []

        let validatedRoot = try validateSourceRoot()
        let result = try await scanSource(sourceRoot: validatedRoot)
        totalScanned += result.scanned
        songsCreated += result.created
        duplicatesSkipped += result.skipped
        failedFiles += result.failed
        for (reason, count) in result.reasons {
            failedReasons[reason, default: 0] += count
        }
        failedSamples.append(contentsOf: result.samples)

        // 不再需要 cleanupRemovedFiles — CAS 模式下 DB 是 append-only 的元数据仓库，
        // 源文件可以随时删除，不影响已有 Song 记录。
        // 播放永远从 CAS 读取。

        let elapsed = String(format: "%.1fs", Date().timeIntervalSince(start))

        let summary: Logger.Metadata = [
            "totalScanned": .stringConvertible(totalScanned),
            "songsCreated": .stringConvertible(songsCreated),
            "duplicatesSkipped": .stringConvertible(duplicatesSkipped),
            "failedFiles": .stringConvertible(failedFiles),
            "elapsed": .string(elapsed),
        ]
        if failedFiles > 0 {
            var metadata = summary
            metadata["failedReasons"] = .string(
                failedReasons
                    .sorted { $0.key < $1.key }
                    .map { "\($0.key)=\($0.value)" }
                    .joined(separator: ",")
            )
            logger?.error("scan finished with failures", metadata: metadata)
        } else {
            logger?.info("scan finished", metadata: summary)
        }

        return ScanResult(
            totalScanned: totalScanned,
            songsCreated: songsCreated,
            duplicatesSkipped: duplicatesSkipped,
            failedFiles: failedFiles,
            elapsed: elapsed,
            failedReasons: failedReasons,
            failedSamples: Array(failedSamples.prefix(Self.failureSampleLimit))
        )
    }

    // MARK: - Source Scanner

    private struct SourceScanResult {
        let scanned: Int
        let created: Int
        let skipped: Int
        let failed: Int
        let reasons: [String: Int]
        let samples: [ScanFailureSample]
    }

    /// 把单文件失败归一成稳定的原因分类。
    ///
    /// 重点是能一眼分开「格式/内容问题」与「资源耗尽」：issue #125 里 fd 耗尽的 5085 个
    /// 失败以前只是 `failedFiles` 里的一个数字，分类后直接是 `too_many_open_files=5085`。
    static func failureReason(for error: Error) -> String {
        switch error {
        case let audioError as AudioError:
            switch audioError {
            case .decoderNotImplemented: return "decoder_not_implemented"
            case .decodeFailed: return "decode_failed"
            case .unsupportedFormat: return "unsupported_format"
            case .fileNotFound: return "not_found"
            case .invalidPCMData: return "invalid_pcm_data"
            }
        case is MusicImportError:
            return "unsupported_format"
        case is ScanAPIError:
            // importStableSnapshot 的一致性检查：扫描期间源文件被替换或改动
            return "source_changed"
        default:
            break
        }

        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain {
            switch Int32(nsError.code) {
            case EMFILE, ENFILE: return "too_many_open_files"
            case ENOSPC: return "disk_full"
            case EACCES, EPERM: return "permission_denied"
            case ENOENT: return "not_found"
            default: return "posix_error"
            }
        }
        return "other"
    }

    private func validateSourceRoot() throws -> URL {
        let configuredRoot = URL(fileURLWithPath: sourceRoot).standardizedFileURL

        do {
            let values = try configuredRoot.resourceValues(forKeys: [
                .isDirectoryKey,
                .isSymbolicLinkKey,
            ])
            guard values.isSymbolicLink != true else {
                throw ScanAPIError.rootUnavailable("SCAN_ROOT must not be a symbolic link")
            }
            guard values.isDirectory == true else {
                throw ScanAPIError.rootUnavailable("SCAN_ROOT is not a directory")
            }
            guard fileManager.isReadableFile(atPath: configuredRoot.path) else {
                throw ScanAPIError.rootUnavailable("SCAN_ROOT is not readable")
            }
        } catch let error as ScanAPIError {
            throw error
        } catch {
            throw ScanAPIError.rootUnavailable("SCAN_ROOT does not exist or cannot be accessed")
        }

        return configuredRoot.resolvingSymlinksInPath().standardizedFileURL
    }

    private func scanSource(sourceRoot: URL) async throws -> SourceScanResult {
        var scanned = 0
        var created = 0
        var skipped = 0
        var failed = 0
        var reasons: [String: Int] = [:]
        var samples: [ScanFailureSample] = []

        let keys: [URLResourceKey] = [
            .isDirectoryKey,
            .isRegularFileKey,
            .isSymbolicLinkKey,
        ]
        guard let enumerator = fileManager.enumerator(
            at: sourceRoot,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            throw ScanAPIError.rootUnavailable("SCAN_ROOT cannot be enumerated")
        }

        while let candidate = enumerator.nextObject() as? URL {
            guard let values = try? candidate.resourceValues(forKeys: Set(keys)) else {
                continue
            }
            if values.isSymbolicLink == true {
                if values.isDirectory == true {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard values.isRegularFile == true else { continue }

            let standardizedCandidate = candidate.standardizedFileURL
            guard isContained(standardizedCandidate, in: sourceRoot) else { continue }

            let resolvedCandidate = standardizedCandidate
                .resolvingSymlinksInPath()
                .standardizedFileURL
            guard isContained(resolvedCandidate, in: sourceRoot) else { continue }

            let relativePath = String(
                standardizedCandidate.path.dropFirst(sourceRoot.path.count + 1)
            )
            let fullPath = standardizedCandidate.path

            let ext = (relativePath as NSString).pathExtension.lowercased()
            guard AudioFormat.from(fileExtension: ext) != nil else { continue }

            scanned += 1

            do {
                switch try await importStableSnapshot(
                    sourceURL: URL(fileURLWithPath: fullPath),
                    relativePath: relativePath
                ) {
                case .created:
                    created += 1
                case .duplicate:
                    skipped += 1
                }
            } catch {
                // 单个文件失败不影响扫描继续，但必须留痕：
                // 以前这里只有 `failed += 1`，fd 耗尽导致的 5000+ 失败完全静默（issue #125）。
                failed += 1
                let reason = Self.failureReason(for: error)
                reasons[reason, default: 0] += 1
                if samples.count < Self.failureSampleLimit {
                    samples.append(
                        ScanFailureSample(path: relativePath, reason: reason, error: "\(error)")
                    )
                }
                logger?.error("scan failed", metadata: [
                    "path": .string(relativePath),
                    "reason": .string(reason),
                    "error": .string("\(error)"),
                ])
                continue
            }
        }

        return SourceScanResult(
            scanned: scanned,
            created: created,
            skipped: skipped,
            failed: failed,
            reasons: reasons,
            samples: samples
        )
    }

    private struct SourceIdentity: Equatable {
        let device: UInt64
        let inode: UInt64
        let fileSize: Int64
        let modificationSeconds: Int64
        let modificationNanoseconds: Int64
    }

    private func sourceIdentity(for url: URL) throws -> SourceIdentity {
        var info = stat()
        guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            throw ScanAPIError.rootUnavailable("Scan candidate changed or is not a regular file")
        }
        #if canImport(Darwin)
        let modificationSeconds = Int64(info.st_mtimespec.tv_sec)
        let modificationNanoseconds = Int64(info.st_mtimespec.tv_nsec)
        #else
        let modificationSeconds = Int64(info.st_mtim.tv_sec)
        let modificationNanoseconds = Int64(info.st_mtim.tv_nsec)
        #endif
        return SourceIdentity(
            device: UInt64(info.st_dev),
            inode: UInt64(info.st_ino),
            fileSize: Int64(info.st_size),
            modificationSeconds: modificationSeconds,
            modificationNanoseconds: modificationNanoseconds
        )
    }

    private func importStableSnapshot(
        sourceURL: URL,
        relativePath: String
    ) async throws -> MusicImportService.ImportResult {
        let identityBefore = try sourceIdentity(for: sourceURL)
        let snapshotDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("orz_scan_\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: snapshotDirectory, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: snapshotDirectory) }

        let snapshotURL = snapshotDirectory.appendingPathComponent(
            "source.\(sourceURL.pathExtension.lowercased())"
        )
        try fileManager.copyItem(at: sourceURL, to: snapshotURL)
        snapshotDidCopy?(sourceURL)

        let identityAfter = try sourceIdentity(for: sourceURL)
        guard identityAfter == identityBefore else {
            throw ScanAPIError.rootUnavailable("Scan candidate changed while it was being copied")
        }

        return try await importer.importFile(
            sourcePath: snapshotURL.path,
            relativePath: relativePath
        )
    }

    private func isContained(_ candidate: URL, in root: URL) -> Bool {
        let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return candidate.path.hasPrefix(rootPrefix)
    }

}
