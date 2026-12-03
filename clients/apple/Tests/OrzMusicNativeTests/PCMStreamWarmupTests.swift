import Foundation
import Testing
@testable import OrzMusicNative

/// `PCMStreamWarmup` 的所有权契约：换下一首要销毁旧的，命中要交出句柄，
/// 未命中要自己销毁 —— 这三条错任何一条都会泄漏一个解码器。
struct PCMStreamWarmupTests {

    private var midiFixture: Data {
        let bytes: [UInt8] = [
            UInt8(ascii: "M"), UInt8(ascii: "T"), UInt8(ascii: "h"), UInt8(ascii: "d"),
            0, 0, 0, 6, 0, 0, 0, 1, 0, 96,
            UInt8(ascii: "M"), UInt8(ascii: "T"), UInt8(ascii: "r"), UInt8(ascii: "k"),
            0, 0, 0, 15,
            0, 0xC0, 0,
            0, 0x90, 60, 100,
            96, 0x80, 60, 0,
            0, 0xFF, 0x2F, 0,
        ]
        return Data(bytes)
    }

    private func writeFixture() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("orz-warmup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("fixture.mid")
        try midiFixture.write(to: url)
        return url
    }

    @Test func `Prepare then take hands the stream over`() throws {
        let warmup = PCMStreamWarmup()
        let url = try writeFixture()
        defer {
            warmup.clear()
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }

        #expect(warmup.prepare(path: url.path, format: "mid"))
        #expect(warmup.isWarm(path: url.path))

        let stream = warmup.take(path: url.path, format: "mid")
        #expect(stream != nil)
        #expect(stream?.info.channels == 2)
        #expect(!warmup.isWarm(path: url.path), "取走之后缓存必须放手")
        stream?.close()
    }

    @Test func `Take with a different path discards the warm stream`() throws {
        let warmup = PCMStreamWarmup()
        let url = try writeFixture()
        defer {
            warmup.clear()
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }

        #expect(warmup.prepare(path: url.path, format: "mid"))
        #expect(warmup.take(path: "/tmp/other.raw", format: "mid") == nil)
        #expect(!warmup.isWarm(path: url.path))
    }

    @Test func `Preparing twice keeps a single warm entry`() throws {
        let warmup = PCMStreamWarmup()
        let url = try writeFixture()
        defer {
            warmup.clear()
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }

        #expect(warmup.prepare(path: url.path, format: "mid"))
        #expect(warmup.prepare(path: url.path, format: "mid"))
        #expect(warmup.isWarm(path: url.path))
        warmup.clear()
        #expect(!warmup.isWarm(path: url.path))
    }

    @Test func `Missing file cannot be warmed`() {
        let warmup = PCMStreamWarmup()
        #expect(!warmup.prepare(path: "/nonexistent/orz.raw", format: "mid"))
        #expect(warmup.take(path: "/nonexistent/orz.raw", format: "mid") == nil)
    }
}
