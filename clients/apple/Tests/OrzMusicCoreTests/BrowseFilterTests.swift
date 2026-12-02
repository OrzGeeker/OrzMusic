import Testing
@testable import OrzMusicCore

/// 浏览筛选的语义：**格式与分组二选一，格式优先**。
///
/// 锁这几条是因为 2026-12-02 的 bug 就出在这里 —— 侧栏点分组时只改了状态、
/// 没有触发查询，用户看到「列表没反应」。这类回归用状态断言最省事，
/// 不需要真的跑 UI。
struct BrowseFilterTests {

    @Test func `Default is unfiltered`() {
        let filter = BrowseFilter()
        #expect(filter.queryFormat == nil)
        #expect(filter.queryGroup == nil)
        #expect(filter.isFiltering == false)
    }

    @Test func `Selecting a group filters by group only`() {
        var filter = BrowseFilter()
        filter.selectGroup("retro")

        #expect(filter.group == "retro")
        #expect(filter.format == nil)
        #expect(filter.queryGroup == "retro")
        #expect(filter.queryFormat == nil)
        #expect(filter.isFiltering)
    }

    @Test func `Selecting a format sends format, keeps group for the menu`() {
        var filter = BrowseFilter()
        filter.selectFormat("xm")

        // 查询只发 format …
        #expect(filter.queryFormat == "xm")
        #expect(filter.queryGroup == nil)
        // … 但分组要同步，侧栏与格式菜单才知道作用域。
        #expect(filter.group == FormatCatalog.meta(format: "xm").group)
    }

    @Test func `Cross-group format is cleared when switching group`() {
        var filter = BrowseFilter()
        filter.selectFormat("xm")      // modules
        filter.selectGroup("retro")

        #expect(filter.format == nil)
        #expect(filter.queryGroup == "retro")
    }

    @Test func `Same-group select keeps the format`() {
        var filter = BrowseFilter()
        filter.selectFormat("xm")                      // modules
        filter.selectGroup(FormatCatalog.meta(format: "xm").group)

        #expect(filter.format == "xm")
        #expect(filter.queryFormat == "xm")
    }

    @Test func `Toggling a format twice returns to the group`() {
        var filter = BrowseFilter()
        filter.toggleFormat("sid")
        #expect(filter.queryFormat == "sid")

        filter.toggleFormat("sid")
        #expect(filter.queryFormat == nil)
        #expect(filter.queryGroup == FormatCatalog.meta(format: "sid").group)
    }

    @Test func `Toggling the selected group clears it`() {
        var filter = BrowseFilter()
        filter.toggleGroup("retro")
        #expect(filter.queryGroup == "retro")

        filter.toggleGroup("retro")
        #expect(filter.queryGroup == nil)
        #expect(filter.isFiltering == false)
    }

    @Test func `Reset clears both`() {
        var filter = BrowseFilter()
        filter.selectFormat("sid")
        filter.reset()

        #expect(filter.queryFormat == nil)
        #expect(filter.queryGroup == nil)
        #expect(filter.isFiltering == false)
    }

    /// 只要选了格式就不该再发 group ——否则服务端行为取决于它自己内部的优先级，
    /// 客户端与服务端出现分歧时最难查。
    @Test func `Group is never sent together with a format`() {
        var filter = BrowseFilter()
        for format in ["xm", "mod", "sid", "mp3"] {
            filter.selectFormat(format)
            #expect(filter.queryFormat != nil)
            #expect(filter.queryGroup == nil, "\(format) 同时发出了 group")
        }
    }
}
