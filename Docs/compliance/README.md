# 上线合规总览

三个端（Web / Apple / Android）要"正式上线"需要的合规事项，按条目编号、逐条确认推进。

- 每条有唯一 ID，跨端引用和提交信息里直接写 ID（例如 `feat(web): 页脚备案号占位 (WEB-05)`）。
- 状态只认这五种，别自创：

| 标记 | 含义 |
|---|---|
| ✅ | 已满足，有代码或产物可验证 |
| 🟡 | 有实现但不完整（缺一半、只在本机、只在一个端） |
| ⛔ | 外部阻塞（等账号/资质/法务决策），本仓库无法单方面推进 |
| ⬜ | 待办，可直接开工 |
| 🙋 | **需要你提供输入**（备案号、账号、域名、授权文件） |

## 三端现状（2026-12-02）

| 端 | 上线形态 | 版本 | 最大阻塞 |
|---|---|---|---|
| Web | 已公网可访问 `https://music.jokerhub.cn` | 服务端 0.3.0 | 备案号（占位已就绪） |
| Apple | 未分发 | 0.5.0（iOS/macOS 26.0+） | **GPLv3 与 App Store 冲突**、无归档/上传管线 |
| Android | 未上架 | 0.9.0（versionCode 900） | 隐私政策未托管、表单未填、账号未注册 |

## 需要你决策的四件事（挡住后续所有工作）

| ID | 决策 | 选项 | 影响 |
|---|---|---|---|
| D-01 | Apple 是否上 App Store | A. 换 `builtin-lite`（Apache-2.0）+ 服务端转码 → 可上架<br>B. 不上架，Developer ID 公证 DMG / Ad Hoc<br>C. **等 LIC-01~03 回信**（当前选择） | 决定 APP 系列整条工作量（差 1~2 周） |
| D-02 | 曲库版权立场 | A. 定位"客户端"，曲库由用户自建服务器提供<br>B. 官方实例只放明确可再分发的曲目<br>C. 只做内测/TestFlight | 决定两端的过审概率，非技术 |
| D-03 | Apple 最低系统 | 保持 26.0 / 降到 18 或 17 | 受众规模 vs 改动量 |
| D-04 | 是否进国内安卓商店 | 进 / 不进 | 进则需软著（1~2 月）+ 各商店资质 |

## 需要你提供的外部输入

| ID | 内容 | 用途 | 缺失时的影响 |
|---|---|---|---|
| 🙋 I-01 | ICP 备案号（`jokerhub.cn`） | Web 页脚、App Store Connect、国内商店 | 页面不显示该行（**不影响现有内容**），商店提交被卡 |
| 🙋 I-02 | 公安联网备案号 | Web 页脚 | 同上 |
| 🙋 I-03 | 隐私政策托管 URL | Play/App Store 必填 | 无法提交 |
| ✅ I-04 | Google Play 开发者账号 | 上传 AAB | 已配置（App ID `4972320527021449873`，内部测试 0.11.0 已发布） |
| 🙋 I-05 | iOS Distribution 证书 + App Store profile | 归档上传 | 无法提交 |
| 🙋 I-06 | 曲库授权说明（若走 D-02 的 B） | 审核备注 | 5.2 被拒风险 |

## 阶段路线

| 阶段 | 内容 | 条目 | 预估 |
|---|---|---|---|
| 1 | Web 合规补齐 | WEB-01 ~ WEB-06 | 1~2 天 |
| 2 | Android 上架 | AND-01 ~ AND-09 | 技术 2~3 天 + 等账号 |
| 3 | Apple 分发 | APP-01 ~ APP-09 | 决策后 1~2 周 |
| 4 | 国内商店（可选） | AND-10 ~ AND-12 | 资质周期 1~2 月 |

**建议顺序**：阶段 1（便宜、立刻能用、顺带解决 Android 的隐私政策 URL）→ 阶段 2 → 决策 D-01 后进阶段 3。

## 分端清单

- [Web](web.md)
- [Android](android.md)
- [Apple](apple.md)

## 进度记录

| 日期 | 提交 | 条目 | 说明 |
|---|---|---|---|
| 2026-12-02 | — | — | 建立清单，实测三端现状；生产已确认 0.1.2 |
| 2026-12-02 | 本批 | WEB-05 | 备案号占位落地（`SiteCompliance` + 侧栏块），缺省不影响页面；测试 5 例 |
| 2026-12-02 | 本批 | APP-01 / LIC-01~03 | 三封 GPL 例外请求草稿就绪（sidplayfp / asap / sc68），等发出与回信 |
| 2026-12-03 | 本批 | LIC-03 / LIC-04 | sc68 通过 GitHub issue 发出（zingzong#2）；发现源码树含 Wothke 的 webAudio68，需第二个许可或改回 pristine 2.2.1；决定**不用服务端解码妥协** |
| 2026-12-03 | `v0.1.3` | — | 服务端 0.1.3 已发布（含 `?group=` 与备案号占位），镜像 digest `sha256:ea74ad79…d4d94a`，待部署生产 |
| 2026-12-02 | 本批 | LIC-01 / LIC-02 | 改用 GitHub issue 发出：libsidplayfp#289、asap#5；LIC-03（sc68）无官方 GitHub 仓库，待 SourceForge 账号 |
| 2026-12-11 | — | LIC-01~03 | 巡检：三个 issue 均 OPEN 且 **0 评论**（等 9/9/8 天），按规则 12-16 / 12-17 起 ping |
| 2026-12-11 | 本批 | LIC-04 | 找到渠道 `info@wothke.ch`（About 页）并**发出**（用户手动）；核实他的代码**已在原生 libsc68.a 里**（`-DEMSCRIPTEN=1`），不是可绕过的形式问题 |
| 2026-12-13 | `v0.2.0` | LIC-04 | Jürgen 回复 "Fine by me" → LIC-04 ✅ 获批（附条件：Benjamin 也要同意），原文存 `license-exceptions/approvals/webaudio68.md`；LIC-03 增加邮件通道 `benjihan@users.sourceforge.net` 并已发出 |
| 2026-12-13 | `v0.2.0` | — | 服务端 0.2.0 已发布（外链分享页 `/s/:id`、嵌入版 `/embed/:id`、四种播放模式），镜像 digest `sha256:075a2323…3e2517`，**已部署生产**（`/api/health` 返回 `version=0.2.0`、`commit=8ef386a`） |
| 2026-12-30 | 本批 | WEB-06 / WEB-08 / WEB-09 | 播放列表写保护（写操作需 `ADMIN_API_TOKEN`，前端附带令牌）；stream 与写操作按 IP 令牌桶限流；`/robots.txt`、`/sitemap.xml` 与首页 OG/Twitter 元数据 |
| 2026-12-30 | 本批 | WEB-07（应用侧） | HTTPS 响应加 HSTS；80→443 301 仍待生产反代配置（示例已入 `Docs/deployment.md`） |
| 2026-12-30 | 本批 | APP-06 | Info.plist 补齐项核对完成（iOS 走 project.yml `INFOPLIST_KEY_*`，macOS 走 `bundle.sh`；当前离线分发不启用 macOS 沙盒） |
| 2026-12-30 | 本批 | APP-08 / APP-09 | ASC 已配：分类 MUSIC、年龄 4+、版权、三语应用/版本本地化、隐私 URL、支持/营销 URL；iOS/macOS 审核备注已写入；iPhone 6.9" 截图 2 张已生成（iPad/macOS 截图与内容版权声明待补） |
| 2026-12-30 | `v0.3.0` | WEB-01/02/03/06/07/08/09 | 服务端 0.3.0 构建并部署生产 ECS（digest `sha256:886c6f40…b3df`）；`/license`、`/privacy`、`/robots.txt`、`/sitemap.xml` 均 200；nginx 80→443 301 + 单一 HSTS `includeSubDomains` 已验证；播放列表写保护 401 已验证 |
| 2026-12-30 | `v0.3.1` | WEB-10 | 生产升级 0.3.1：响应头 `X-OrzMusic-Version/Commit`、首页/法务页/分享页显示服务端版本；macOS 截图重拍并替换 ASC 三语，修复 Apple 客户端 macOS 详情/队列/设置/焦点框/侧栏双按钮 |
| 2026-12-31 | `v0.3.2` | 依赖升级 | 生产 ECS 升级到 0.3.2（OrzAudioCore 1.6.1 / ASAP 8.0.1，digest `sha256:7187662a…fd9d9`）；发布包 `deploy-0.3.2`，数据库备份 `orzmusic-db-0.3.2-20261230T161456Z.dump`；`/api/health` 与公网 `X-OrzMusic-Version: 0.3.2`、smoke 全绿 |
| 2026-12-30 | 本批 | APP-08 | iPad 13" 截图（2064×2752）已生成；iPhone/iPad 截图已上传 ASC iOS 三个语言本地化；ASC 内容版权声明已设 `USES_THIRD_PARTY_CONTENT`；剩 macOS 截图（本机锁屏）与 App Privacy 表单（ASC API 不提供） |
| 2026-12-31 | `apple-v0.6.0` | APP-07 | 补齐 macOS App Store 分发：新增 `apple-appstore.yml` 构建签名 `.pkg` 并上传 ASC（平台 `osx`）；ASC iOS/macOS 版本草稿对齐 `0.6.0`；`apple-v0.6.0` Release 添加 `OrzMusic-macos-0.6.0-appstore.pkg` |
| 2026-12-31 | `android-v0.11.0` | AND-05/06 | Google Play 内部测试发布 0.11.0（versionCode 1100，AAB 已签名）；专用服务账号 `orzmusic-play-publisher` 仅授权测试轨道，凭据存 `~/Downloads/Credentials/Projects/OrzMusic/GooglePlay/`；新增 `clients/android/scripts/upload-play.sh`（委托 EasyRelease `play-publish`） |
