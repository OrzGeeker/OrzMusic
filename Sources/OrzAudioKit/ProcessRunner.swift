import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// 异步进程执行结果
public struct ProcessResult: Sendable {
    public let stdout: Data
    public let stderr: Data
    public let terminationStatus: Int32

    public var stdoutString: String? {
        String(data: stdout, encoding: .utf8)
    }

    public var stderrString: String? {
        String(data: stderr, encoding: .utf8)
    }
}

public enum ProcessRunnerError: LocalizedError {
    case timedOut(arguments: [String], timeout: TimeInterval)

    public var errorDescription: String? {
        switch self {
        case .timedOut(let arguments, let timeout):
            return "Process timed out after \(timeout)s: \(arguments.joined(separator: " "))"
        }
    }
}

/// 子进程退出事件的分发器。
///
/// `terminationHandler` 会在任意后台线程回调，这里把「进程退出」和「等待到期」都收敛成
/// 一次 continuation 恢复：等待方要么拿到退出码，要么拿到 `nil` 表示等到截止时刻仍未退出。
private final class ProcessExitBox: @unchecked Sendable {
    private let lock = NSLock()
    private var status: Int32?
    private var waiters: [UUID: CheckedContinuation<Int32?, Never>] = [:]
    private var timers: [UUID: DispatchWorkItem] = [:]

    /// 由 `terminationHandler` 调用；重复调用会被忽略。
    func recordExit(status: Int32) {
        lock.lock()
        guard self.status == nil else {
            lock.unlock()
            return
        }
        self.status = status
        let continuations = Array(waiters.values)
        let timers = Array(self.timers.values)
        waiters.removeAll()
        self.timers.removeAll()
        lock.unlock()

        for timer in timers { timer.cancel() }
        for continuation in continuations { continuation.resume(returning: status) }
    }

    /// 等待进程退出；`deadline` 为 `nil` 时一直等。
    /// - Returns: 退出码；`nil` 表示等到 `deadline` 仍未退出。
    func awaitExit(deadline: DispatchTime?) async -> Int32? {
        let token = UUID()
        return await withCheckedContinuation { continuation in
            lock.lock()
            if let finishedStatus = status {
                lock.unlock()
                continuation.resume(returning: finishedStatus)
                return
            }
            waiters[token] = continuation
            guard let deadline else {
                lock.unlock()
                return
            }
            let timer = DispatchWorkItem { [weak self] in
                self?.expire(token)
            }
            timers[token] = timer
            lock.unlock()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: deadline, execute: timer)
        }
    }

    private func expire(_ token: UUID) {
        lock.lock()
        guard let continuation = waiters.removeValue(forKey: token) else {
            lock.unlock()
            return
        }
        timers.removeValue(forKey: token)
        lock.unlock()
        continuation.resume(returning: nil)
    }
}

/// 一次性排空并关闭一根 pipe。
///
/// 必须显式 `close()`：在 Linux（swift-corelibs-foundation）上 `FileHandle` 析构不保证调用
/// `close(2)`，旧实现在 `terminationHandler` 里读完就丢，于是每个子进程调用漏掉 2 个 pipe
/// 读端 fd —— 就是 issue #125：Docker 默认 `nofile=1024` 时导入约 448 首后 EMFILE，
/// 剩余文件全部计入 `failedFiles` 且日志里没有任何错误。
///
/// 读也必须在子进程运行期间就开始：若等进程退出后再读，输出超过 pipe 缓冲
/// （Linux 上 64 KiB）时子进程会卡在 `write(2)` 上永远退不出去。
private final class PipeReader: @unchecked Sendable {
    private let reading: FileHandle
    private let writing: FileHandle
    private let group = DispatchGroup()
    private let lock = NSLock()
    private var buffer = Data()

    init(_ pipe: Pipe) {
        self.reading = pipe.fileHandleForReading
        self.writing = pipe.fileHandleForWriting
    }

    /// 子进程成功启动后调用：后台把读端读到 EOF，然后关闭读端 fd。
    func start() {
        group.enter()
        DispatchQueue.global(qos: .utility).async { [self] in
            let data = reading.readDataToEndOfFile()
            lock.lock()
            buffer = data
            lock.unlock()
            try? reading.close()
            group.leave()
        }
    }

    /// 等读端读到 EOF（fd 已关闭）并取回内容；超过 `grace` 秒就放弃等待。
    func finish(grace: TimeInterval = 10) -> Data {
        _ = group.wait(timeout: .now() + grace)
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }

    /// 子进程根本没启动起来时调用：pipe 两端都还在父进程手里，需要自己关。
    func closeUnstarted() {
        try? reading.close()
        try? writing.close()
    }
}

/// 异步进程执行器
///
/// 将 Foundation.Process 包装为 async/await 模式，
/// 避免 waitUntilExit() 阻塞 Swift Concurrency 线程池。
public enum ProcessRunner {

    /// `terminate()`（SIGTERM）之后等子进程退出的宽限期，超过就 SIGKILL。
    ///
    /// 超时路径必须把子进程真正收掉，否则 pipe 写端不关、读端永远读不到 EOF，
    /// 既漏 fd 又漏进程（issue #125 的「超时路径同样处理」）。
    private static let terminationGrace: TimeInterval = 5

    /// 异步运行一个进程，返回 stdout/stderr
    /// - Parameter process: 已配置好的 Process 实例
    /// - Returns: ProcessResult（stdout、stderr、退出码）
    public static func run(_ process: Process, timeout: TimeInterval? = nil) async throws -> ProcessResult {
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let stdoutReader = PipeReader(stdoutPipe)
        let stderrReader = PipeReader(stderrPipe)
        let exitBox = ProcessExitBox()

        // 必须在 run() 之前注册：进程极短命时，run() 之后再挂 handler 会错过退出事件，
        // continuation 永远不恢复。
        process.terminationHandler = { proc in
            exitBox.recordExit(status: proc.terminationStatus)
        }

        do {
            try process.run()
        } catch {
            // 子进程没起来（fd 耗尽时的 EMFILE/EAGAIN 等）：父进程侧 pipe 两端都还开着。
            stdoutReader.closeUnstarted()
            stderrReader.closeUnstarted()
            throw error
        }

        // 进程已经在跑，立刻开始排空 pipe，避免大输出把子进程阻塞在 write(2) 上。
        stdoutReader.start()
        stderrReader.start()

        let arguments = process.arguments ?? []

        if let timeout {
            if let status = await exitBox.awaitExit(deadline: .now() + timeout) {
                return finish(status: status, stdout: stdoutReader, stderr: stderrReader)
            }

            // 超时：先 SIGTERM，等不到再 SIGKILL，最后排空 pipe 关掉 fd。
            // 注意：Linux（swift-corelibs-foundation）上 SIGTERM 后的退出通知可能晚到，
            // 所以这个罕见路径最多会多等一个 `terminationGrace` 才抛错 —— 宁可慢一点，
            // 也要确认子进程真的收掉（否则 pipe 写端不关，读端永远等不到 EOF）。
            process.terminate()
            if await exitBox.awaitExit(deadline: .now() + terminationGrace) == nil {
                // 只在进程确实还在跑时升级，避免对已回收、可能被复用的 pid 发信号。
                if process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                }
                _ = await exitBox.awaitExit(deadline: .now() + terminationGrace)
            }
            _ = stdoutReader.finish(grace: terminationGrace)
            _ = stderrReader.finish(grace: terminationGrace)
            throw ProcessRunnerError.timedOut(arguments: arguments, timeout: timeout)
        }

        // 没有超时：只在进程真正退出时返回。-1 只可能来自状态机异常，按失败处理。
        let status = await exitBox.awaitExit(deadline: nil) ?? -1
        return finish(status: status, stdout: stdoutReader, stderr: stderrReader)
    }

    /// 等两根 pipe 读到 EOF（fd 已关闭）后组装结果。
    private static func finish(
        status: Int32,
        stdout: PipeReader,
        stderr: PipeReader
    ) -> ProcessResult {
        let stdoutData = stdout.finish()
        let stderrData = stderr.finish()
        return ProcessResult(
            stdout: stdoutData,
            stderr: stderrData,
            terminationStatus: status
        )
    }

    /// 异步运行一个命令行工具并返回 stdout 字符串
    /// - Parameters:
    ///   - executable: 可执行文件路径（默认 /usr/bin/env）
    ///   - arguments: 参数列表
    ///   - environment: 可选的环境变量
    /// - Returns: stdout 字符串（去除首尾空白）
    public static func execute(
        _ executable: String = "/usr/bin/env",
        arguments: [String],
        environment: [String: String]? = nil,
        timeout: TimeInterval? = nil
    ) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let env = environment {
            process.environment = env
        }

        let result = try await run(process, timeout: timeout)
        return (result.stdoutString ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 异步运行一个进程并返回 stdout 原始字节（用于二进制输出，如解压数据）
    /// - Parameters:
    ///   - executable: 可执行文件路径
    ///   - arguments: 参数列表
    /// - Returns: stdout 的原始 Data
    public static func executeRaw(
        _ executable: String,
        arguments: [String],
        timeout: TimeInterval? = nil
    ) async throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let result = try await run(process, timeout: timeout)
        return result.stdout
    }
}
