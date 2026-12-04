import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
import Testing
import Vapor
import Fluent
import FluentSQLiteDriver
@testable import App
@testable import OrzAudioKit

/// issue #125 的门禁用例。
///
/// 复现条件必须是**低 fd 上限**，所以这些用例默认跳过，只在 CI 的
/// `ulimit -n 1024 && ORZ_LOW_NOFILE_GATE=1 swift test --skip-build --filter LowFileDescriptorGateTests`
/// 这一步里跑（Docker 默认 `nofile=1024`，就是报告里出事的那条线）。
///
/// 旧实现在 Linux 上每启动一个子进程漏 2 个 pipe 读端；扫描每个文件都要跑一次
/// `sha256sum`（`CasStorageService.computeSHA256`），所以约 450 个文件后 EMFILE，
/// 剩余文件全部静默计入 `failedFiles` —— 正好是报告里的 448 首。
@Suite(.serialized) struct LowFileDescriptorGateTests {

    private static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["ORZ_LOW_NOFILE_GATE"] == "1"
    }

    /// 当前进程的 `RLIMIT_NOFILE` 软上限。
    private func descriptorLimit() -> Int? {
        var limit = rlimit()
        // glibc 的 getrlimit 收 `Int32`，Darwin 的 RLIMIT_* 已经就是 Int32。
        #if canImport(Darwin)
        let resource = RLIMIT_NOFILE
        #else
        let resource = Int32(RLIMIT_NOFILE.rawValue)
        #endif
        guard getrlimit(resource, &limit) == 0 else { return nil }
        return Int(limit.rlim_cur)
    }

    private func openDescriptorCount() -> Int {
        let directory = FileManager.default.fileExists(atPath: "/proc/self/fd")
            ? "/proc/self/fd"
            : "/dev/fd"
        return (try? FileManager.default.contentsOfDirectory(atPath: directory).count) ?? -1
    }

    private func makeApp() async throws -> Application {
        let app = try await Application.make(.testing)
        app.databases.use(.sqlite(.memory), as: .sqlite)
        app.migrations.add(CreateArtist())
        app.migrations.add(CreateAlbum())
        app.migrations.add(CreateSong())
        app.migrations.add(CreateSongListIndexes())
        app.migrations.add(CreateSearchTrigramIndexes())
        app.migrations.add(CreatePlaylist())
        app.migrations.add(CreatePlaylistSongPivot())
        app.casStorage = CasStorageService(
            root: NSTemporaryDirectory() + "cas-nofile-gate-\(UUID().uuidString)"
        )
        try await app.autoMigrate()
        return app
    }

    // MARK: - 机制层：子进程调用本身不漏 fd

    @Test(.enabled(if: LowFileDescriptorGateTests.isEnabled))
    func testManyProcessRunsStayUnderLowDescriptorLimit() async throws {
        let limit = try #require(descriptorLimit(), "getrlimit 不可用")
        #expect(limit <= 1024, "该门禁需要以 `ulimit -n 1024` 运行，当前上限 \(limit)")

        // 600 次 > 1024 / 2：旧实现（每次漏 2 个 pipe fd）必然在中途 EMFILE。
        for index in 0..<600 {
            do {
                _ = try await ProcessRunner.execute("/usr/bin/env", arguments: ["true"])
            } catch {
                Issue.record("第 \(index) 次子进程调用失败，疑似 fd 泄漏把上限耗尽：\(error)")
                return
            }
        }

        #expect(openDescriptorCount() < 256, "600 次子进程调用后 fd 数异常：\(openDescriptorCount())")
    }

    // MARK: - 端到端：扫描整库不漏 fd

    @Test(.enabled(if: LowFileDescriptorGateTests.isEnabled))
    func testScanOfManyFilesStaysUnderLowDescriptorLimit() async throws {
        let limit = try #require(descriptorLimit(), "getrlimit 不可用")
        #expect(limit <= 1024, "该门禁需要以 `ulimit -n 1024` 运行，当前上限 \(limit)")

        let base = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("scan-nofile-gate-\(UUID().uuidString)")
        let root = base.appendingPathComponent("root")
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        // 用模块格式（.v2m）对齐报告的曲库：每个文件都会走 CAS 的 `sha256sum` 探测，
        // 也就每个文件一次子进程调用。内容各不相同 → 不会命中 duplicate 分支。
        let files = 500
        for index in 0..<files {
            let name = String(format: "Artist %03d - Track %03d.v2m", index, index)
            try Data("v2m-fixture-\(index)".utf8).write(to: root.appendingPathComponent(name))
        }

        let app = try await makeApp()
        let casRoot = app.casStorage.root
        defer {
            scheduleShutdown(app)
            try? FileManager.default.removeItem(atPath: casRoot)
        }

        let scanner = MusicScannerService(sourceRoot: root.path, cas: app.casStorage, db: app.db)
        let result = try await scanner.scan()

        #expect(result.totalScanned == files)
        #expect(result.failedFiles == 0, "失败原因：\(result.failedReasons)")
        #expect(result.songsCreated == files)
        #expect(openDescriptorCount() < 256, "扫描 \(files) 个文件后 fd 数异常：\(openDescriptorCount())")
    }
}
