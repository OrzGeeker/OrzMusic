import Foundation

public struct FormatMeta: Hashable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let group: String
    public let count: Int

    public init(id: String, label: String, group: String, count: Int = 0) {
        self.id = id
        self.label = label
        self.group = group
        self.count = count
    }
}

public struct FormatGroup: Hashable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let items: [FormatMeta]

    public init(id: String, label: String, items: [FormatMeta]) {
        self.id = id
        self.label = label
        self.items = items
    }

    public var count: Int { items.reduce(0) { $0 + $1.count } }
}

/// 网页端侧栏的「格式分组」在客户端的对应物。
///
/// 分组只影响浏览方式，不参与播放策略判断 —— 策略只看 `DecoderManifest`
/// 与后端 `playStrategy`。新增格式时优先让它落到 `other`。
public enum FormatCatalog {
    public static let groupOrder = ["modules", "retro", "synth", "standard", "other"]

    public static let groupLabels: [String: String] = [
        "modules": "模块音乐",
        "retro": "复古主机",
        "synth": "芯片与合成",
        "standard": "常规音频",
        "other": "其他格式",
    ]

    public static let standardFormats: [(id: String, label: String)] = [
        ("mp3", "MP3"), ("ogg", "OGG"), ("flac", "FLAC"),
        ("wav", "WAV"), ("m4a", "M4A"), ("aac", "AAC"), ("opus", "OPUS"),
    ]

    /// 只补**不在** `DecoderManifest` 里的格式（清单里有的以清单为准，
    /// 否则会覆盖掉清单分组——历史上 ahx/thx 就是这么被分错组的，
    /// 导致侧栏「复古主机」的计数比列表条数少 63）。
    public static let extraGroups: [String: String] = [
        "nsfe": "retro",
        "sap": "retro", "vgm": "retro", "vgz": "retro", "gym": "retro",
        "ay": "retro", "gbs": "retro", "hes": "retro", "kss": "retro",
        "sgc": "retro", "gb": "retro", "pce": "retro",
        "rad": "synth", "hsc": "synth", "amd": "synth", "d00": "synth",
        "v2m": "synth", "midi": "synth",
    ]

    private static let known: [String: FormatMeta] = {
        var map: [String: FormatMeta] = [:]
        for format in DecoderManifest.formats {
            map[format.id] = FormatMeta(id: format.id, label: format.label, group: format.group)
        }
        for entry in standardFormats {
            map[entry.id] = FormatMeta(id: entry.id, label: entry.label, group: "standard")
        }
        for (id, group) in extraGroups {
            map[id] = FormatMeta(id: id, label: id.uppercased(), group: group)
        }
        return map
    }()

    public static func meta(format: String, count: Int = 0) -> FormatMeta {
        let id = format.lowercased()
        if let known = known[id] {
            return FormatMeta(id: known.id, label: known.label, group: known.group, count: count)
        }
        return FormatMeta(id: id, label: id.uppercased(), group: "other", count: count)
    }

    public static func groups(counts: [FormatCount]) -> [FormatGroup] {
        let items = counts
            .filter { $0.count > 0 && !$0.format.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { row -> FormatMeta in
                let base = meta(format: row.format, count: row.count)
                // 服务端分组优先：它是 `/api/songs?group=` 过滤时用的同一张表，
                // 本地清单漂移时以它为准，分组计数才不会和列表条数打架。
                guard let serverGroup = row.group, !serverGroup.isEmpty else { return base }
                return FormatMeta(id: base.id, label: base.label, group: serverGroup, count: base.count)
            }
            .reduce(into: [String: FormatMeta]()) { partial, item in
                partial[item.id] = item
            }
            .values
            .sorted { lhs, rhs in
                let lhsOrder = groupOrder.firstIndex(of: lhs.group) ?? groupOrder.count
                let rhsOrder = groupOrder.firstIndex(of: rhs.group) ?? groupOrder.count
                if lhsOrder != rhsOrder { return lhsOrder < rhsOrder }
                // 组内按曲目数降序：服务端返回的是字母序，直接展示会把 FC 1.3 排在 MOD 前面。
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.label < rhs.label
            }

        return groupOrder.compactMap { group in
            let groupItems = items.filter { $0.group == group }
            guard !groupItems.isEmpty else { return nil }
            return FormatGroup(id: group, label: groupLabels[group] ?? group, items: groupItems)
        }
    }

    public static func groupLabel(_ id: String) -> String { groupLabels[id] ?? id }
}
