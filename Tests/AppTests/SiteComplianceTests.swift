import Foundation
@testable import App
import Testing

/// `SiteCompliance` 的语义约定：**没配 = 页面里没有这个东西**。
///
/// 这些测试守住三件事：
/// 1. 未配置时 `isVisible == false`（模板整块不输出，页面与接入前一致）；
/// 2. 空白串等同于未配置（不能渲染出空白链接）；
/// 3. 部分配置时只亮对应那一项，不影响其它项。
@Suite struct SiteComplianceTests {

    @Test func testEmptyEnvironmentRendersNothing() {
        let compliance = SiteCompliance.resolve(environment: [:])

        #expect(compliance.isVisible == false)
        #expect(compliance.hasIcpFiling == false)
        #expect(compliance.hasPoliceFiling == false)
        #expect(compliance.hasSourceCode == false)
        #expect(compliance.icpFilingNumber == nil)
    }

    @Test func testBlankValuesAreTreatedAsMissing() {
        let compliance = SiteCompliance.resolve(environment: [
            "ICP_FILING_NUMBER": "   ",
            "POLICE_FILING_NUMBER": "",
            "SOURCE_CODE_URL": "\n\t ",
        ])

        #expect(compliance.isVisible == false)
        #expect(compliance.icpFilingNumber == nil)
        #expect(compliance.policeFilingNumber == nil)
        #expect(compliance.sourceCodeURL == nil)
    }

    @Test func testFilingNumberIsTrimmed() {
        let compliance = SiteCompliance.resolve(environment: [
            "ICP_FILING_NUMBER": "  京ICP备00000000号-1 \n",
        ])

        #expect(compliance.isVisible == true)
        #expect(compliance.hasIcpFiling == true)
        #expect(compliance.icpFilingNumber == "京ICP备00000000号-1")
        // 只配了备案号时，其它两项仍然不显示
        #expect(compliance.hasPoliceFiling == false)
        #expect(compliance.hasSourceCode == false)
    }

    @Test func testAllThreeConfigured() {
        let compliance = SiteCompliance.resolve(environment: [
            "ICP_FILING_NUMBER": "京ICP备00000000号-1",
            "POLICE_FILING_NUMBER": "京公网安备 11010802000000号",
            "SOURCE_CODE_URL": "https://github.com/OrzGeeker/OrzMusic/tree/v0.1.2",
        ])

        #expect(compliance.isVisible == true)
        #expect(compliance.hasIcpFiling)
        #expect(compliance.hasPoliceFiling)
        #expect(compliance.hasSourceCode)
        #expect(compliance.sourceCodeURL == "https://github.com/OrzGeeker/OrzMusic/tree/v0.1.2")
    }

    /// 模板里硬编码了这两个查询入口，法规要求备案号能点过去；改动时同步模板。
    @Test func testFilingQueryURLs() {
        #expect(SiteCompliance.miitFilingURL == "https://beian.miit.gov.cn/")
        #expect(SiteCompliance.policeFilingURL == "https://beian.mps.gov.cn/")
    }
}
