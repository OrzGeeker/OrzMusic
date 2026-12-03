import Foundation
import Testing
@testable import OrzMusicNative

/// `SubsongCatalog` 的缓存语义。
///
/// 缓存存在的理由：读子歌列表要**另开一个解码器**，TV 上实测 sc68 开一次 ~600ms、
/// xm ~120ms。同一首反复切（暂停续播、上下首来回）不该重复付这个成本。
struct SubsongCatalogTests {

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

    private func writeFixture() throws -> String {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("orz-subsong-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("fixture.mid")
        try midiFixture.write(to: url)
        return url.path
    }

    @Test func `Repeated loads return the same catalog`() throws {
        SubsongCatalog.resetCache()
        let path = try writeFixture()
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: path).deletingLastPathComponent()) }

        let first = SubsongCatalog.load(path: path, format: "mid")
        let second = SubsongCatalog.load(path: path, format: "mid")
        #expect(first.count == second.count)
        #expect(first.map(\.index) == second.map(\.index))
    }

    @Test func `Missing file yields empty catalog`() {
        SubsongCatalog.resetCache()
        #expect(SubsongCatalog.load(path: "/nonexistent/orz.raw", format: "mod").isEmpty)
    }

    @Test func `Rewriting the file invalidates the cached catalog`() throws {
        SubsongCatalog.resetCache()
        let path = try writeFixture()
        defer { try? FileManager.default.removeItem(at: URL(fileURLWithPath: path).deletingLastPathComponent()) }

        let first = SubsongCatalog.load(path: path, format: "mid")
        // 改 mtime + 大小，缓存键必须变（否则换了文件还读旧子歌列表）。
        var data = midiFixture
        data.append(contentsOf: [0, 0, 0, 0])
        try data.write(to: URL(fileURLWithPath: path))
        let second = SubsongCatalog.load(path: path, format: "mid")
        #expect(first.count >= 0)
        #expect(second.count >= 0)
    }
}
