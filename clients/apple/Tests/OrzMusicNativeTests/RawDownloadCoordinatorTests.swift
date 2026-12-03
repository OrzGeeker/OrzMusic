import Foundation
import Testing
@testable import OrzMusicNative

/// `RawDownloadCoordinator` 的行为契约，与 Android `SingleFlightTest` 对齐。
///
/// 背景：预热和真正的播放会同时要同一首曲子；没有合并时会各发一次请求
/// （TV 上实测同一首 `it` 被下两次、各 ~500ms）。
struct RawDownloadCoordinatorTests {

    private struct Boom: Error {}

    @Test func `Concurrent fetches for the same key share one request`() async throws {
        let coordinator = RawDownloadCoordinator()
        let counter = Counter()

        let results = try await withThrowingTaskGroup(of: URL.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    try await coordinator.fetch(key: "same") {
                        await counter.increment()
                        try await Task.sleep(nanoseconds: 50_000_000)
                        return URL(fileURLWithPath: "/tmp/same.raw")
                    }
                }
            }
            var urls: [URL] = []
            for try await url in group { urls.append(url) }
            return urls
        }

        #expect(await counter.value == 1)
        #expect(results.count == 8)
        #expect(Set(results.map(\.path)) == ["/tmp/same.raw"])
        #expect(await coordinator.inflightCount == 0)
    }

    @Test func `Different keys run independently`() async throws {
        let coordinator = RawDownloadCoordinator()
        let counter = Counter()

        try await withThrowingTaskGroup(of: URL.self) { group in
            for key in ["a", "b"] {
                group.addTask {
                    try await coordinator.fetch(key: key) {
                        await counter.increment()
                        return URL(fileURLWithPath: "/tmp/\(key).raw")
                    }
                }
            }
            for try await _ in group {}
        }

        #expect(await counter.value == 2)
    }

    @Test func `Failure reaches every waiter and clears the table`() async {
        let coordinator = RawDownloadCoordinator()

        async let first: URL? = {
            try? await coordinator.fetch(key: "bad") { throw Boom() }
        }()
        async let second: URL? = {
            try? await coordinator.fetch(key: "bad") { throw Boom() }
        }()
        let results = await [first, second]

        #expect(results.allSatisfy { $0 == nil })
        #expect(await coordinator.inflightCount == 0)
    }

    @Test func `Runs again after completion`() async throws {
        let coordinator = RawDownloadCoordinator()
        let counter = Counter()
        for index in 0..<3 {
            _ = try await coordinator.fetch(key: "k") {
                await counter.increment()
                return URL(fileURLWithPath: "/tmp/\(index).raw")
            }
        }
        #expect(await counter.value == 3)
    }
}

/// 小的并发计数器（Swift Testing 的并发用例里不能直接用 `var`）。
private actor Counter {
    private(set) var value = 0

    func increment() { value += 1 }
}
