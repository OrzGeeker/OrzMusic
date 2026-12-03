import Foundation

/// 同一个 raw 文件的并发下载合并（single-flight）。
///
/// 为什么需要：预热路径（`prewarmUpcoming`）和真正的 `play()` 会同时要同一首曲子的
/// 原始文件。没有合并时两边都看不到缓存、各自发一次请求 —— TV 上实测到同一首 `it`
/// 被下了两次、各 ~500ms（`OrzPerf` 日志 `rawFor cached=false ms=507` ×2），
/// 既浪费流量也让切换更慢。
///
/// 语义：
/// - 同 key 的调用共享同一个 Task，**只发一次**请求；
/// - 不缓存结果（文件本身已经是缓存），Task 结束就从表里移除，避免常驻内存；
/// - 任一调用方取消不会取消别人的下载（共享 Task 不绑定调用方的生命周期），
///   只有所有等待者都走了才由 URLSession 自己的超时收尾。
public actor RawDownloadCoordinator {
    public typealias Fetcher = @Sendable () async throws -> URL

    public static let shared = RawDownloadCoordinator()

    private var inflight: [String: Task<URL, Error>] = [:]

    public init() {}

    /// 正在进行的下载数量（测试用）。
    public var inflightCount: Int { inflight.count }

    public func fetch(key: String, _ fetcher: @escaping Fetcher) async throws -> URL {
        if let existing = inflight[key] {
            return try await existing.value
        }

        // 用 detached 而不是继承调用方的 Task：一个调用方取消（比如用户快速切歌）
        // 不应该把另一个调用方（预热）正在等的下载一起掐掉。
        let task = Task.detached(priority: .userInitiated) { try await fetcher() }
        inflight[key] = task
        defer { inflight[key] = nil }
        return try await task.value
    }
}
