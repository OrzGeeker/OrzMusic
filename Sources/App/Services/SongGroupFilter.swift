import Foundation

/// 浏览分组 → 格式集合。
///
/// 为什么服务端也要有这份表：`/api/songs?group=modules` 要在 SQL 里过滤，
/// 但"分组"不是数据库字段 —— 它是格式的集合（`decoder-manifest.json` 里每个
/// 格式的 `group`）。客户端把分组当浏览入口，服务端就要能按分组查，
/// 否则客户端只能本地过滤已加载的 50 条，翻页和总数都是错的。
///
/// **唯一真相是 `decoder-manifest.json`**：这份表必须与它一致。
/// `SongGroupFilterTests` 会拿生成的
/// `Resources/Public/audio/decoder-manifest.generated.js` 逐条校验，
/// SDK 新增格式却忘了更新这里时，CI 直接失败。
///
/// `standard`（mp3/ogg/flac/wav/m4a/aac/opus）不在解码清单里 ——
/// 它们是浏览器原生播放的容器格式，分组只用于浏览。
enum SongGroupFilter {

    /// 分组 id → 该组的格式（小写）。
    static let groups: [String: [String]] = [
        "modules": ["xm", "mod", "it", "s3m", "mo3", "mtm", "fc13", "fc14"],
        "retro": ["nsf", "spc", "sid", "sc68", "ym", "sap", "ahx", "thx"],
        "synth": ["mid", "v2m", "bp", "rad", "d00", "hsc", "amd"],
        "standard": ["mp3", "ogg", "flac", "wav", "m4a", "aac", "opus"],
    ]

    /// 与客户端侧栏一致的分组顺序（只用于文档与校验，不参与查询）。
    static let orderedIDs = ["modules", "retro", "synth", "standard", "other"]

    /// 分组对应的格式列表；未知分组返回 nil（由调用方决定报错还是忽略）。
    ///
    /// 大小写不敏感：客户端历史上用过 `Modules` 这种写法，静默返回空列表
    /// 比 400 更难查。
    static func formats(inGroup id: String) -> [String]? {
        groups[id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
    }

    /// 某个格式属于哪个分组（未知格式返回 nil）。
    ///
    /// `/api/songs/formats` 会把结果带给客户端：客户端自己的静态清单与这里一旦
    /// 漂移（历史上 ahx/thx 就分错了组），侧栏的分组计数会和列表条数对不上。
    static func group(of format: String) -> String? {
        let key = format.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return groups.first { $0.value.contains(key) }?.key
    }
}
