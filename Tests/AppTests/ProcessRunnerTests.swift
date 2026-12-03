import Foundation
import Testing
@testable import OrzAudioKit

/// `ProcessRunner` 的资源所有权测试。
///
/// 背景（issue #125）：旧实现只在 `terminationHandler` 里 `readDataToEndOfFile()`，
/// 不显式关闭 pipe。Linux 上（swift-corelibs-foundation）FileHandle 析构不保证 `close(2)`，
/// 于是每个子进程调用固定漏 2 个 pipe 读端 fd；Docker 默认 `nofile=1024` 时，
/// 导入约 448 首后 EMFILE，剩余文件全部静默计入 `failedFiles`。
///
/// 这些用例在 macOS 上不会复现泄漏（NSFileHandle 析构会关 fd），但 Linux CI 会跑同一份
/// 代码，所以它们是这类回归的守门用例。
@Suite(.serialized) struct ProcessRunnerTests {

    /// 数「指向 pipe 的 fd」：Linux 上读 `/proc/self/fd` 的 readlink 目标。
    /// 比数总 fd 更抗干扰（并发用例里 ffmpeg 临时打开的 fd 不会被误算）。
    /// macOS 读不到 readlink 目标，返回 nil 由调用方退回总数。
    private func pipeDescriptorCount() -> Int? {
        guard FileManager.default.fileExists(atPath: "/proc/self/fd") else { return nil }
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: "/proc/self/fd")) ?? []
        return entries.reduce(into: 0) { count, entry in
            guard entry.allSatisfy(\.isNumber) else { return }
            let target = try? FileManager.default.destinationOfSymbolicLink(
                atPath: "/proc/self/fd/\(entry)"
            )
            if target?.hasPrefix("pipe:") == true { count += 1 }
        }
    }

    private func openDescriptorCount() -> Int {
        let directory = FileManager.default.fileExists(atPath: "/proc/self/fd")
            ? "/proc/self/fd"
            : "/dev/fd"
        return (try? FileManager.default.contentsOfDirectory(atPath: directory).count) ?? -1
    }

    /// 轮询等 fd 回落到 `baseline`，最多 `timeout` 秒，返回最终观测值。
    private func settledDescriptorCount(
        baseline: Int,
        timeout: TimeInterval,
        pipeOnly: Bool
    ) async -> Int {
        func measure() -> Int {
            if pipeOnly, let pipes = pipeDescriptorCount() { return pipes }
            return openDescriptorCount()
        }
        var current = measure()
        let deadline = Date().addingTimeInterval(timeout)
        while current > baseline, Date() < deadline {
            try? await Task.sleep(nanoseconds: 250_000_000)
            current = measure()
        }
        return current
    }

    /// 泄漏预算：一次运行漏 2 个 fd，40 次就是 80，这里留足余量但仍然卡在泄漏量之下。
    private func descriptorBudget(pipeOnly: Bool) -> Int {
        // 数总数时允许并发用例带来的波动，但仍然远小于「40 次 × 2」。
        pipeOnly ? 16 : 60
    }

    @Test func testManyRunsDoNotLeakPipeDescriptors() async throws {
        let runs = 40
        // 预热一次，避免首次运行的惰性 fd 计入增长。
        _ = try await ProcessRunner.execute("/usr/bin/env", arguments: ["printf", "warmup"])

        let pipeOnly = pipeDescriptorCount() != nil
        let before = pipeDescriptorCount() ?? openDescriptorCount()
        for _ in 0..<runs {
            let output = try await ProcessRunner.execute("/usr/bin/env", arguments: ["printf", "ok"])
            #expect(output == "ok")
        }
        let after = pipeDescriptorCount() ?? openDescriptorCount()

        #expect(
            after - before <= descriptorBudget(pipeOnly: pipeOnly),
            "fd 增长 \(after - before)（\(before) → \(after)），\(runs) 次子进程调用后疑似 pipe fd 泄漏"
        )
    }

    @Test func testFailedLaunchReleasesPipeDescriptors() async throws {
        let runs = 20
        let pipeOnly = pipeDescriptorCount() != nil
        let before = pipeDescriptorCount() ?? openDescriptorCount()

        for _ in 0..<runs {
            let missing = "/nonexistent/orz-process-runner-\(UUID().uuidString)"
            await #expect(throws: (any Error).self) {
                _ = try await ProcessRunner.execute(missing, arguments: [])
            }
        }

        let after = pipeDescriptorCount() ?? openDescriptorCount()
        #expect(
            after - before <= descriptorBudget(pipeOnly: pipeOnly),
            "启动失败路径泄漏 fd：\(before) → \(after)"
        )
    }

    @Test func testTimeoutTerminatesChildAndReleasesPipeDescriptors() async throws {
        let runs = 5
        let pipeOnly = pipeDescriptorCount() != nil
        let before = pipeDescriptorCount() ?? openDescriptorCount()

        for _ in 0..<runs {
            await #expect(throws: ProcessRunnerError.self) {
                _ = try await ProcessRunner.execute(
                    "/usr/bin/env",
                    arguments: ["sleep", "30"],
                    timeout: 0.2
                )
            }
        }

        let after = pipeDescriptorCount() ?? openDescriptorCount()
        #expect(
            after - before <= descriptorBudget(pipeOnly: pipeOnly),
            "超时路径泄漏 fd：\(before) → \(after)"
        )

        // 超时路径还会等一下子进程真正退出（Linux 上退出通知可能晚到），所以这里
        // 轮询等 fd 回落：必须是「稍后关」，不能是「永不关」。
        let settled = await settledDescriptorCount(baseline: before, timeout: 10, pipeOnly: pipeOnly)
        #expect(
            settled - before <= (pipeOnly ? 0 : 2),
            "超时路径的 pipe fd 没有回收：\(before) → \(settled)"
        )
    }

    @Test func testLargeOutputDoesNotDeadlock() async throws {
        // 输出远大于 Linux pipe 缓冲（64 KiB）：旧实现在进程退出后才读 pipe，
        // 子进程会卡在 write(2) 上永远退不出去（30s 超时后抛错）。
        let expected = 512 * 1024
        let result = try await ProcessRunner.executeRaw(
            "/usr/bin/env",
            arguments: ["dd", "if=/dev/zero", "bs=1024", "count=512"],
            timeout: 30
        )
        #expect(result.count == expected)
    }

    @Test func testCapturesStdoutStderrAndExitStatus() async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["sh", "-c", "printf out; printf err >&2; exit 3"]

        let result = try await ProcessRunner.run(process)
        #expect(result.stdoutString == "out")
        #expect(result.stderrString == "err")
        #expect(result.terminationStatus == 3)
    }
}
