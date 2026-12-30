import Foundation
import Vapor

/// 单个令牌桶策略：容量（突发请求数）与每秒补充速率。
struct RateLimitPolicy: Sendable, Equatable {
    let capacity: Double
    let refillPerSecond: Double
}

/// 限流配置（WEB-08）。默认值偏宽松，正常播放完全不受影响；
/// 可用环境变量覆盖（见 `Docs/deployment.md`）：
///
/// - `RATE_LIMIT_STREAM_BURST` / `RATE_LIMIT_STREAM_REFILL_PER_SECOND`
/// - `RATE_LIMIT_PLAYLIST_WRITE_BURST` / `RATE_LIMIT_PLAYLIST_WRITE_REFILL_PER_SECOND`
struct RateLimitConfiguration: Sendable, Equatable {
    let stream: RateLimitPolicy
    let playlistWrite: RateLimitPolicy

    static let `default` = RateLimitConfiguration(
        stream: RateLimitPolicy(capacity: 30, refillPerSecond: 0.5),
        playlistWrite: RateLimitPolicy(capacity: 10, refillPerSecond: 0.2)
    )

    init(
        stream: RateLimitPolicy = RateLimitPolicy(capacity: 30, refillPerSecond: 0.5),
        playlistWrite: RateLimitPolicy = RateLimitPolicy(capacity: 10, refillPerSecond: 0.2)
    ) {
        self.stream = stream
        self.playlistWrite = playlistWrite
    }

    init(environment: [String: String]) {
        func number(_ key: String, fallback: Double) -> Double {
            guard let raw = environment[key],
                  let value = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
                  value.isFinite, value >= 0 else { return fallback }
            return value
        }
        self.init(
            stream: RateLimitPolicy(
                capacity: max(1, number("RATE_LIMIT_STREAM_BURST", fallback: 30)),
                refillPerSecond: number("RATE_LIMIT_STREAM_REFILL_PER_SECOND", fallback: 0.5)
            ),
            playlistWrite: RateLimitPolicy(
                capacity: max(1, number("RATE_LIMIT_PLAYLIST_WRITE_BURST", fallback: 10)),
                refillPerSecond: number("RATE_LIMIT_PLAYLIST_WRITE_REFILL_PER_SECOND", fallback: 0.2)
            )
        )
    }
}

/// 需要限流的请求分类。只覆盖高成本/写入口，普通读取接口不限流。
enum RateLimitRule: Hashable, Sendable {
    case stream
    case playlistWrite

    var keyPrefix: String {
        switch self {
        case .stream: return "stream"
        case .playlistWrite: return "playlist-write"
        }
    }

    static func classify(_ request: Request) -> RateLimitRule? {
        let path = request.url.path
        if request.method == .GET || request.method == .HEAD {
            // GET /api/songs/:id/stream（serverDecode 会触发转码并写缓存）
            let parts = path.split(separator: "/", omittingEmptySubsequences: true)
            if parts.count == 4,
               parts[0] == "api", parts[1] == "songs", parts[3] == "stream" {
                return .stream
            }
            return nil
        }
        if request.method == .POST || request.method == .PUT || request.method == .DELETE || request.method == .PATCH {
            if path == "/api/playlists" || path.hasPrefix("/api/playlists/") {
                return .playlistWrite
            }
        }
        return nil
    }
}

/// 按客户端 IP 记账的进程内令牌桶。单实例部署足够；多实例部署时
/// 需要把限流移到反向代理层（见 `Docs/deployment.md`）。
actor TokenBucketRateLimiter {
    private struct Bucket {
        var tokens: Double
        var lastRefill: Date
    }

    private var buckets: [String: Bucket] = [:]
    private let now: @Sendable () -> Date
    private let maxBuckets: Int

    init(now: @escaping @Sendable () -> Date = { Date() }, maxBuckets: Int = 4096) {
        self.now = now
        self.maxBuckets = maxBuckets
    }

    /// 消耗一个令牌；被拒绝时返回建议的 `Retry-After` 秒数。
    func consume(key: String, policy: RateLimitPolicy) -> (allowed: Bool, retryAfter: Int) {
        let current = now()
        var bucket = buckets[key] ?? Bucket(tokens: policy.capacity, lastRefill: current)
        let elapsed = max(0, current.timeIntervalSince(bucket.lastRefill))
        if elapsed > 0 {
            bucket.tokens = min(policy.capacity, bucket.tokens + elapsed * policy.refillPerSecond)
            bucket.lastRefill = current
        }

        if bucket.tokens >= 1 {
            bucket.tokens -= 1
            buckets[key] = bucket
            pruneIfNeeded(now: current)
            return (true, 0)
        }

        buckets[key] = bucket
        pruneIfNeeded(now: current)
        let deficit = 1 - bucket.tokens
        let seconds = policy.refillPerSecond > 0 ? deficit / policy.refillPerSecond : 60
        return (false, max(1, Int(ceil(seconds))))
    }

    private func pruneIfNeeded(now: Date) {
        guard buckets.count > maxBuckets else { return }
        let cutoff = now.addingTimeInterval(-600)
        buckets = buckets.filter { $0.value.lastRefill >= cutoff }
    }
}

/// 按 IP 对 `/api/songs/:id/stream` 与播放列表写操作做令牌桶限流（WEB-08）。
struct RateLimitMiddleware: AsyncMiddleware {
    private struct ErrorBody: Content {
        let error: String
        let reason: String
        let code: Int
    }

    private let configuration: RateLimitConfiguration
    private let limiter: TokenBucketRateLimiter

    init(
        configuration: RateLimitConfiguration = .init(environment: ProcessInfo.processInfo.environment),
        limiter: TokenBucketRateLimiter = TokenBucketRateLimiter()
    ) {
        self.configuration = configuration
        self.limiter = limiter
    }

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        guard let rule = RateLimitRule.classify(request) else {
            return try await next.respond(to: request)
        }

        let policy = rule == .stream ? configuration.stream : configuration.playlistWrite
        let key = "\(rule.keyPrefix):\(Self.clientIP(request))"
        let result = await limiter.consume(key: key, policy: policy)
        guard result.allowed else {
            let response = Response(status: .tooManyRequests)
            response.headers.replaceOrAdd(name: .retryAfter, value: "\(result.retryAfter)")
            response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            try? response.content.encode(
                ErrorBody(
                    error: "rate_limited",
                    reason: "Too many requests; retry after \(result.retryAfter)s",
                    code: 429
                ),
                as: .json
            )
            return response
        }

        return try await next.respond(to: request)
    }

    /// 反向代理后面优先取 `X-Forwarded-For` 的第一个地址（代理应覆盖该头），
    /// 否则回退到 TCP 对端地址。
    static func clientIP(_ request: Request) -> String {
        if let forwarded = request.headers.first(name: .xForwardedFor),
           let first = forwarded.split(separator: ",").first {
            let address = first.trimmingCharacters(in: .whitespacesAndNewlines)
            if !address.isEmpty { return address }
        }
        if let realIP = request.headers.first(name: "X-Real-IP"),
           !realIP.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return realIP.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return request.remoteAddress?.ipAddress ?? "unknown"
    }
}
