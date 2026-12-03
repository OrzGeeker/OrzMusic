import Foundation
import OrzAudioCoreStream
import os.lock

/// 预热下一首的 `PCMStream`（decoder open + ring 分配）。
///
/// 为什么：首播延迟的固定成本是**解码器 open**，不是下载 —— TV 上实测
/// `xm` 121ms、`sc68` 618ms，而预热过的 raw 下载只要 1ms。既然下一首的文件
/// 已经提前落盘，顺手把 open 也做掉，切歌就只剩「起流出声」。
///
/// 语义：
/// - **只保留一个**流（下一首）。`PCMStream` 自带 2 秒 ring（48k stereo ≈ 768KB），
///   多留没有意义。
/// - `prepare` 不调用 `start()`：解码线程要等真正播放时才起，预热只付 open 的成本。
/// - `take` 把所有权**转移**给播放器；路径/格式不匹配时销毁预热并返回 nil，
///   调用方照常 open。
/// - 用 unfair lock 而不是 actor：`NativePCMPlayer.play(source:)` 是同步 API，
///   不想为了取一个句柄把它改成 async。
public final class PCMStreamWarmup: @unchecked Sendable {
    public static let shared = PCMStreamWarmup()

    private struct Entry {
        let path: String
        let format: String
        let stream: PCMStream
    }

    private var lock = os_unfair_lock_s()
    private var entry: Entry?

    public init() {}

    /// 预热 [path]。已经预热过同一个文件时不重复 open。
    @discardableResult
    public func prepare(path: String, format: String) -> Bool {
        os_unfair_lock_lock(&lock)
        let alreadyWarm = entry?.path == path && entry?.format == format
        os_unfair_lock_unlock(&lock)
        if alreadyWarm { return true }

        let started = CFAbsoluteTimeGetCurrent()
        guard let stream = try? PCMStream.open(contentsOfFile: path, format: format) else {
            return false
        }
        let milliseconds = (CFAbsoluteTimeGetCurrent() - started) * 1000

        os_unfair_lock_lock(&lock)
        let previous = entry
        entry = Entry(path: path, format: format, stream: stream)
        os_unfair_lock_unlock(&lock)

        // 旧的预热在锁外关掉（close 会等解码线程退出）。
        if let previous, previous.path != path || previous.format != format {
            previous.stream.close()
        }
        NSLog("[OrzPerf] warm format=%@ open=%.0fms", format, milliseconds)
        return true
    }

    /// 取走 [path] 的预热流（所有权转移）。
    public func take(path: String, format: String) -> PCMStream? {
        os_unfair_lock_lock(&lock)
        let current = entry
        entry = nil
        os_unfair_lock_unlock(&lock)

        guard let current else { return nil }
        guard current.path == path, current.format == format else {
            current.stream.close()
            return nil
        }
        return current.stream
    }

    /// 丢弃预热（应用退出 / 切曲库时调用）。
    public func clear() {
        os_unfair_lock_lock(&lock)
        let current = entry
        entry = nil
        os_unfair_lock_unlock(&lock)
        current?.stream.close()
    }

    /// 当前是否已预热该文件（测试/诊断用）。
    public func isWarm(path: String) -> Bool {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        return entry?.path == path
    }
}
