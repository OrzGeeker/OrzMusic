import Foundation

/// 浏览筛选：**格式与分组二选一，格式优先**。
///
/// 这个类型存在的理由是两个容易反复踩的坑：
///
/// 1. `format` 和 `group` 本来是两条独立的筛选路径，但服务端只有一份结果。
///    两个都非空时到底发哪个，如果没有唯一答案，就会出现「侧栏停在复古主机、
///    列表却是 SID」这种自相矛盾的状态。
/// 2. 分组是「格式的集合」，客户端用它既做筛选、又做格式菜单的作用域
///    （选中某组时菜单只列该组格式）。所以选中格式后 `group` 要跟着同步成它
///    所属的分组，但**不能**把 `group` 一起发给服务端。
///
/// 规则集中在这里，`AppModel` 只做转发；Apple 端与后续 Android/Web 端可以
/// 复用同一套语义（`BrowseFilterTests` 锁住行为）。
public struct BrowseFilter: Equatable, Sendable {
    /// 当前选中的单个格式（`xm` / `mp3` …），最具体。
    public private(set) var format: String?
    /// 当前浏览分组（`modules` / `retro` / `synth` / `standard`），
    /// 同时是格式菜单的作用域。
    public private(set) var group: String?

    public init(format: String? = nil, group: String? = nil) {
        self.format = format
        self.group = group
    }

    /// 发给服务端的 `format` 参数。
    public var queryFormat: String? { format }

    /// 发给服务端的 `group` 参数 —— 只在没有具体格式时才有意义。
    public var queryGroup: String? { format == nil ? group : nil }

    /// 是否处于任何筛选状态（用于标题/摘要里区分「全部曲目」）。
    public var isFiltering: Bool { format != nil || group != nil }

    /// 选一个分组。传 nil 表示回到「全部曲目」。
    ///
    /// 跨组时清掉具体格式，避免出现「标题是 A 组、列表是 B 格式」。
    /// 同组已选格式则保留（等于从「组内某格式」退到「整个组」）。
    public mutating func selectGroup(_ id: String?) {
        group = id
        if let format, let id, FormatCatalog.meta(format: format).group != id {
            self.format = nil
        }
    }

    /// 选一个格式。传 nil 表示退出格式筛选，回到所属分组。
    public mutating func selectFormat(_ id: String?) {
        format = id
        if let id {
            // 侧栏与格式菜单都跟随所属分组，但查询仍然只发 format。
            group = FormatCatalog.meta(format: id).group
        }
    }

    public mutating func reset() {
        format = nil
        group = nil
    }

    /// 切换某个格式：已选中则取消（侧栏点同一个格式两次回到整组）。
    public mutating func toggleFormat(_ id: String) {
        selectFormat(format == id ? nil : id)
    }

    /// 切换某个分组：已选中则取消。
    public mutating func toggleGroup(_ id: String) {
        selectGroup(group == id && format == nil ? nil : id)
    }
}
