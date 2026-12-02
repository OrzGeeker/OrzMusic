import Foundation

/// 站点合规信息：ICP 备案号 / 公安联网备案号 / 对应源码地址。
///
/// 三项全部来自环境变量，**全部可缺省**：
///
/// - 任意一项为空 → 页面**不渲染**那一行（服务端判定，不是 CSS 隐藏）；
/// - 三项全空 → 整个合规块不输出，页面与未接入该项之前完全一致。
///
/// 为什么不做成"渲染出来再隐藏"：隐藏的元素仍在 DOM、无障碍树和搜索引擎眼里，
/// 空链接会变成可点但无目标的死链，反而制造"备案号没填"的对外印象。
///
/// 环境变量：
/// - `ICP_FILING_NUMBER`    例如 `京ICP备12345678号-1`
/// - `POLICE_FILING_NUMBER` 例如 `京公网安备 11010802012345号`
/// - `SOURCE_CODE_URL`      例如 `https://github.com/OrzGeeker/OrzMusic/tree/v0.1.2`
struct SiteCompliance: Encodable, Equatable {

    /// 工信部备案查询入口——法规要求备案号链接到它。
    static let miitFilingURL = "https://beian.miit.gov.cn/"

    /// 公安部备案查询入口。
    static let policeFilingURL = "https://beian.mps.gov.cn/"

    // 值本身（nil = 未配置）
    let icpFilingNumber: String?
    let policeFilingNumber: String?
    let sourceCodeURL: String?

    // Leaf 只能读到 encode 出来的字段，computed property 不参与编码，
    // 所以这几个布尔值必须在 init 里算好并作为存储属性存在。
    let hasIcpFiling: Bool
    let hasPoliceFiling: Bool
    let hasSourceCode: Bool
    let isVisible: Bool

    init(icpFilingNumber: String? = nil,
         policeFilingNumber: String? = nil,
         sourceCodeURL: String? = nil) {
        let icp = SiteCompliance.normalize(icpFilingNumber)
        let police = SiteCompliance.normalize(policeFilingNumber)
        let source = SiteCompliance.normalize(sourceCodeURL)

        self.icpFilingNumber = icp
        self.policeFilingNumber = police
        self.sourceCodeURL = source
        self.hasIcpFiling = icp != nil
        self.hasPoliceFiling = police != nil
        self.hasSourceCode = source != nil
        self.isVisible = icp != nil || police != nil || source != nil
    }

    /// 从环境变量构建。默认读进程环境；测试可注入。
    static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> SiteCompliance {
        SiteCompliance(
            icpFilingNumber: environment["ICP_FILING_NUMBER"],
            policeFilingNumber: environment["POLICE_FILING_NUMBER"],
            sourceCodeURL: environment["SOURCE_CODE_URL"]
        )
    }

    /// 去首尾空白；空串按"未配置"处理。
    ///
    /// 只做去空白，不校验格式：备案号各省写法不同（`-1`/`-2` 后缀、是否带空格），
    /// 写死正则会误伤合法值，最终以工信部系统里的字符串为准。
    private static func normalize(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
