import Foundation
@testable import App
import Testing

/// `SongGroupFilter` 是「分组筛选」的服务端唯一实现，而分组的真相在 SDK 的
/// `decoder-manifest.json`（构建时生成成 `decoder-manifest.generated.js`）。
///
/// 这里做的就是**防漂移**：SDK 新增/移动格式，而有人忘了同步这份表时，CI 失败。
@Suite struct SongGroupFilterTests {

    /// 仓库根目录：`Tests/AppTests/xxx.swift` 往上三层。
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // AppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // 仓库根
    }

    /// 从生成的 JS 里读出 `(format, group)` 对：`ORZ_DECODER_FORMATS=[{"id":..,"group":..}]`
    private static func manifestPairs() throws -> [(id: String, group: String)] {
        let url = repoRoot.appendingPathComponent("Resources/Public/audio/decoder-manifest.generated.js")
        let text = try String(contentsOf: url, encoding: .utf8)
        let regex = try NSRegularExpression(
            pattern: #""id":"([a-z0-9]+)","label":"[^"]*","group":"([a-z]+)""#
        )
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let idRange = Range(match.range(at: 1), in: text),
                  let groupRange = Range(match.range(at: 2), in: text)
            else { return nil }
            return (String(text[idRange]), String(text[groupRange]))
        }
    }

    @Test func `Manifest formats are covered by their group`() throws {
        let pairs = try Self.manifestPairs()
        #expect(pairs.count == 23, "解码清单应有 23 个格式，读到 \(pairs.count) 个")

        for pair in pairs {
            let formats = SongGroupFilter.formats(inGroup: pair.group)
            let group = try #require(formats, "manifest 里的分组 \(pair.group) 在 SongGroupFilter 里不存在")
            #expect(
                group.contains(pair.id),
                "格式 \(pair.id) 在 manifest 里属于 \(pair.group)，但 SongGroupFilter 没把它放进去"
            )
        }
    }

    @Test func `Group lookup is case and whitespace insensitive`() {
        #expect(SongGroupFilter.formats(inGroup: "MODULES")?.contains("xm") == true)
        #expect(SongGroupFilter.formats(inGroup: "  retro ")?.contains("sid") == true)
    }

    @Test func `Unknown group returns nil`() {
        #expect(SongGroupFilter.formats(inGroup: "nope") == nil)
        #expect(SongGroupFilter.formats(inGroup: "") == nil)
    }

    @Test func `Groups do not overlap`() {
        var seen: [String: String] = [:]
        for (group, formats) in SongGroupFilter.groups {
            for format in formats {
                if let other = seen[format] {
                    Issue.record("格式 \(format) 同时出现在 \(other) 和 \(group)")
                }
                seen[format] = group
            }
        }
    }

    /// `/api/songs/formats` 用它给每个格式标分组：服务端必须和 manifest 一致。
    @Test func `Group lookup by format matches manifest`() throws {
        for pair in try Self.manifestPairs() {
            #expect(
                SongGroupFilter.group(of: pair.id) == pair.group,
                "格式 \(pair.id) 在 manifest 里是 \(pair.group)，服务端算成 \(SongGroupFilter.group(of: pair.id) ?? "nil")"
            )
        }
        #expect(SongGroupFilter.group(of: "MP3") == "standard")
        #expect(SongGroupFilter.group(of: "no-such-format") == nil)
    }

    /// 容器格式不在解码清单里，但列表页要能按「常规音频」筛。
    @Test func `Standard group covers direct-file formats`() {
        let standard = SongGroupFilter.formats(inGroup: "standard") ?? []
        for format in ["mp3", "ogg", "flac", "wav", "m4a", "aac"] {
            #expect(standard.contains(format))
        }
    }
}
