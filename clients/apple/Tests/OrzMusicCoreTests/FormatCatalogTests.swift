import Testing
@testable import OrzMusicCore

/// 格式分组只影响浏览方式，不参与播放策略。与 Android `FormatCatalog.kt` 对齐。
struct FormatCatalogTests {

    @Test func `Groups merge catalog and server counts`() {
        let groups = FormatCatalog.groups(counts: [
            FormatCount(format: "mod", count: 1093),
            FormatCount(format: "mp3", count: 15),
            FormatCount(format: "sid", count: 48),
            FormatCount(format: "mid", count: 110),
            FormatCount(format: "vgm", count: 2),
            FormatCount(format: "unknownfmt", count: 1),
            FormatCount(format: "mod", count: 1093), // 重复项要去重
        ])

        #expect(groups.map(\.id) == ["modules", "retro", "synth", "standard", "other"])

        let modules = groups.first { $0.id == "modules" }
        #expect(modules?.items.first?.id == "mod")
        #expect(modules?.items.first?.count == 1093)
        #expect(modules?.count == 1093)

        let standard = groups.first { $0.id == "standard" }
        #expect(standard?.items.first?.label == "MP3")

        let retro = groups.first { $0.id == "retro" }
        #expect(retro?.items.contains { $0.id == "sid" } == true)

        let other = groups.first { $0.id == "other" }
        #expect(other?.items.first?.label == "UNKNOWNFMT")
    }

    @Test func `Empty counts produce no groups`() {
        #expect(FormatCatalog.groups(counts: []).isEmpty)
        #expect(FormatCatalog.groups(counts: [FormatCount(format: "mod", count: 0)]).isEmpty)
    }

    @Test func `Meta normalizes known and unknown formats`() {
        let midi = FormatCatalog.meta(format: "MIDI", count: 3)
        #expect(midi.id == "midi")
        #expect(midi.group == "synth")

        #expect(FormatCatalog.meta(format: "xyz").group == "other")
        #expect(FormatCatalog.groupLabel("modules") == "模块音乐")
    }

    @Test func `Group items are ordered by count then label`() {
        let groups = FormatCatalog.groups(counts: [
            FormatCount(format: "it", count: 254),
            FormatCount(format: "xm", count: 3396),
            FormatCount(format: "mod", count: 1093),
        ])
        let modules = groups.first { $0.id == "modules" }
        #expect(modules?.items.map(\.id) == ["xm", "mod", "it"])
    }
}
