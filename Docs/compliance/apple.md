# Apple 合规清单

版本 0.5.0，iOS / macOS **26.0 起**，bundle id `com.jokerhub.orzmusic.apple`，Team `2N62934Y28`。
当前只有**开发签名**（`Apple Development` + 真机 profile），没有归档/上传管线。

## 总览

| ID | 事项 | 状态 | 阻塞 |
|---|---|---|---|
| APP-01 | GPLv3 与 App Store 的冲突 | 🟡 **决策：知情接受风险，按 full profile 上架（2026-12-27，方案 B）** | LIC-01/02/03 仍等回信（不再阻塞上架） |
| APP-02 | Xcode 工程 + archive/export 管线 | ⬜ | APP-01 定路线后可并行 |
| APP-03 | AppIcon 改成 asset catalog（`Assets.car`） | ✅ 2026-12-27 | — |
| APP-04 | `PrivacyInfo.xcprivacy`（UserDefaults 必需原因） | ✅ 已存在并随包拷贝 | — |
| APP-05 | 出口合规声明 `ITSAppUsesNonExemptEncryption` | ✅ 已在 bundle.sh | — |
| APP-06 | Info.plist 补齐（DisplayName / 版权 / 分类 / macOS 沙盒） | ⬜ | — |
| APP-07 | Distribution 证书 + App Store profile | ⬜ | I-05 |
| APP-08 | App Store Connect 资料（截图/备注/隐私 URL） | ⬜ | I-03 |
| APP-09 | 审核备注：如何验证（默认服务器、首启说明） | ⬜ | — |
| APP-10 | 最低系统版本决策（26.0 → 18/17？） | ⛔ | 决策 D-03 |

---

## APP-01 GPLv3 与 App Store

> **2026-12-27 决策：走方案 B —— 知情接受风险，带 full profile（23 格式）上架。**
> 上游许可仍在等回复（LIC-01/02 截止 2027-01-13，LIC-03 截止 2027-01-22），
> 但**不再作为上架阻塞**。决定由项目维护者做出，此处记录以留痕。
>
> - **风险**：LIC-01（libsidplayfp，GPL-2.0+）、LIC-02（asap，GPL-2.0+）、LIC-03（sc68，GPL-3.0+）
>   均未获书面例外；带它们进 App Store 意味着 GPLv3 §6/§7 与 Apple ToS 的冲突**未被解决**。
>   可能的后果：版权人投诉 → App Store 下架；或后续版本被拒。已发生的分发无法追溯消除。
> - **缓解**：完整对应源码（含我们的改动）按版本 tag 公开；`clients/apple/THIRD_PARTY_NOTICES.md`
>   与 app 内许可说明保留全部版权与许可文本；不 relicense；不阻挠用户获取源码。
> - **回滚路径**：若收到投诉或明确拒绝 → 改用 APP-01 原「路线 A」（去掉 `libsidplayfp`
>   / `asap` / `sc68`，换 builtin-lite + 服务端转码）重新提交一版；服务端转码链路
>   本来就保留着（`PlaybackPolicy` 已把 `serverDecode` 当兜底策略），切换成本主要在
>   打包换 profile + 重生成 `DecoderManifest`。
> - **不改的东西**：本轮不改「不做全面流式」的产品决定；不把服务端转码当默认路径。
> - 许可沟通本身继续按台账推进（不复因为决定上架而停；若拿到书面许可，风险归零）。

### 原始调研（2026-12-02 ~ 12-27）

**现状**：`clients/apple/Package.swift` 锁的是
`OrzAudioCore-1.6.0-apple-full.xcframework.zip`，full profile 静态链接
`libsidplayfp` / `asap` / `sc68`（GPL-2.0+/3.0+），整套按 **GPL-3.0-or-later** 分发
（见 `Docs/licensing.md`、`clients/apple/docs/architecture.md:240`）。

Apple 的 DRM 与使用限制被广泛认为与 GPLv3 不兼容。**Do not submit the full
XCFramework to the App Store without a compliance plan.**

### 进行中：向三个上游申请 GPL 例外（2026-12-02 起）

已经调研过"有没有宽松许可的平替库"，结论是 SID 没有、SAP 有、SC68 半有（详见下面「替代库调研」）。
所以先走成本最低的一步：向三个版权持有人申请**仅限应用商店分发的书面额外许可**（GPLv3 §7）。

| 请求 | 上游 | 联系人 | 状态 |
|---|---|---|---|
| LIC-01 | libsidplayfp 3.0.2 | GitHub issue [libsidplayfp#289](https://github.com/libsidplayfp/libsidplayfp/issues/289) | 📤 已发，等回复 |
| LIC-02 | asap 8.0.0 | GitHub issue [pfusik/asap#5](https://github.com/pfusik/asap/issues/5) | 📤 已发，等回复 |
| LIC-03 | sc68 2.2.1（含本地改动） | GitHub issue [benjihan/zingzong#2](https://github.com/benjihan/zingzong/issues/2) | 📤 已发，等回复 |
| LIC-04 | webAudio68 包装层（同一份源码树） | Juergen Wothke `info@wothke.ch` | 📤 已发（2026-12-11），等回复；他的代码已在原生 `libsc68.a` 里，必须拿到 |

台账与邮件草稿：`Docs/compliance/license-exceptions.md`。**在回信之前不动架构**。

### 替代库调研（"不砍格式"能不能靠换库实现）

| 格式 | 结论 | 证据 |
|---|---|---|
| **SID**（48 首） | ❌ 没有可用的宽松许可平替 | `libsidplayfp` GPL-2.0 / `reSID` GPL / VICE GPL / **TinySID GPL-2+**（头注释：Christian Bauer SIDPlayer）/ `sidlite-sys` GPL-2.0 / `resid-rs` GPL。宽松许可的只有两个都不够用：`libsidplayfp/perfect6581`（MIT，但晶体管级、只模拟数字部分、比实时慢几个数量级）、`Breadbin466`（MIT，Rust 原创 6581R4AR 建模，但只有芯片没有播放器、非常新）。MAME 的 `mos6581.cpp` 头写 BSD-3，**实际调用 `residfp`（GPL）**，不干净 |
| **SAP**（32 首） | ✅ 可以自己搭 | POKEY：`rlucencic/esp32xl` 的 `pokey.c`（**MIT**，2026 原创，按 Altirra 手册写）或 MAME `pokey.cpp`（**BSD-3**）；6502：MAME `m6502.cpp`（BSD-3）或自写；容器+初始化自写（~300-500 行）。工作量 1~2 周，风险低 |
| **SC68**（120 首） | 🟡 芯片与 CPU 有 MIT 替代，**replay 层要重写** | `true-grue/ayumi`（**MIT**，AY-3-8910/YM2149）+ `kstenerud/Musashi`（**MIT**，68k）都够用；但 sc68 的 replay 引擎与 mini-OS 陷阱没有公开规范，只能读 GPL 源码理解再重写，4~8 周且冷门曲目易出差异 |

结论：SID 是唯一的硬骨头。所以顺序是 **先要例外 → SAP 若被拒就自研 → SID/SC68 最后决定**。

### 拿到结果后的两条路线

#### A. 换 builtin-lite（Apache-2.0）+ 服务端转码 —— ⛔ 产品上已否决（2026-12-03）

> 决定：**不为了过审牺牲原生播放**，服务端转码不作为妥协方案。若例外全部被拒，
> 走工程路线（permissive 平替 / 自研 replay），而不是把解码挪到服务器。

- 依赖已经具备：
  - 服务端已有 WAV 转码 + 缓存（`Sources/App/Controllers/SongController.swift`，`audio/wav`）
  - Apple 端 `PlaybackPolicy` 已把 `serverDecode` 当兜底策略（`clients/apple/Sources/OrzMusicCore/PlaybackPolicy.swift`）
- 代价：11 个原生 seek 格式（xm/mod/it/s3m/mo3/mtm/fc13/fc14/spc/sc68/sap）变成服务端转码
  → 首帧变慢、拖动体验退化、带宽与服务器 CPU 上升
- 要做：`Package.swift` 换 lite 产物 + 重新生成 `DecoderManifest` + 去掉原生流路径（或按格式分流）
- **前置验证**（建议先做）：拉 lite xcframework，跑一遍 23 个格式，量出哪些走服务端、首帧差多少

#### B. 不进 App Store

- macOS：Developer ID 签名 + **公证（notarytool）** + DMG 直发
- iOS：Ad Hoc / TestFlight 内部。TestFlight 无 FairPlay DRM，GPL 风险显著低于正式上架，
  但仍在 Apple ToS 之下，**不能当长期公开方案**
- 要做：`codesign --options runtime` + `xcrun notarytool submit` + 装订（`xcrun stapler`）

---

## APP-02 Xcode 工程 + archive/export 管线

**现状**：无 `*.xcodeproj`，构建是 `swift build` + `scripts/bundle.sh` 手工拼 `.app`，
只有 ad-hoc / Apple Development 签名。App Store 需要 `xcodebuild archive` 产物
（含 `CFBundleSupportedPlatforms`、`DTPlatformName`、`DTSDKName`、`DTXcode`、`.xcarchive`）。

**要做**
1. 生成 Xcode 工程（XcodeGen `project.yml` 或手写 `.xcodeproj`，把 SPM 包作为本地 package 依赖）
2. 新增 `scripts/archive.sh`：`xcodebuild archive` + `-exportArchive`（`method=app-store-connect`）
3. 新增 `scripts/upload.sh`：`xcrun altool --upload-app` 或 Transporter
4. CI 里加密存 Distribution 证书 / profile（不对齐 App Store 就别做）

**验收**：`xcodebuild archive` 产出 `.xcarchive`；`-exportArchive` 产出可上传的 `.ipa`；
`xcrun altool --validate-app` 通过（无 ITMS 错误）。

---

## APP-03 AppIcon 改 asset catalog（✅ 2026-12-27）

**改动**：
- PNG 从 `Resources/AppIcon/` 移进 `Resources/Assets.xcassets/AppIcon.appiconset/`（+ `Contents.json`），
  `.icns` 仍留 `Resources/AppIcon/` 给 macOS；
- `scripts/bundle.sh` 对 iOS 平台调 `actool` 编译成 `Assets.car`，Info.plist 只声明
  `CFBundleIconName`（删掉散装 `CFBundleIcons` / `CFBundleIconFiles`）；
- `scripts/make-icon.swift` 输出路径跟着改；`scripts/test.sh` 的图标回归同步。

**验收**：`bundle.sh --platform iOSSimulator` 后 `.app/Assets.car` 存在（543KB）、
`Info.plist` 有 `CFBundleIconName=AppIcon` 且无 `CFBundleIcons`；`actool` 无警告。

---

## APP-04 `PrivacyInfo.xcprivacy`

**现状**：不存在。`Sources/OrzMusic/AppSettings.swift` 用 `UserDefaults`（required-reason API）。

**要做**：新增 `Resources/PrivacyInfo.xcprivacy`
- `NSPrivacyAccessedAPITypes`：`NSPrivacyAccessedAPICategoryUserDefaults` → reason `CA92.1`
- `NSPrivacyTracking = false`、`NSPrivacyCollectedDataTypes = []`（无账号、无分析、无广告）
- 若以后加统计 SDK，同步更新

**验收**：`.app` 内含 `PrivacyInfo.xcprivacy`；上传后 App Store Connect 无「privacy manifest」警告。

---

## APP-05 出口合规

`<key>ITSAppUsesNonExemptEncryption</key><false/>`（只有系统网络栈与 Apple 提供的加密）。
不写则每次上传都要在 Connect 里手动回答。

---

## APP-06 Info.plist 补齐

| 键 | 值 | 说明 |
|---|---|---|
| `CFBundleDisplayName` | `OrzMusic` | 桌面显示名 |
| `NSHumanReadableCopyright` | 你的版权行 | 商店与「关于」显示 |
| `LSApplicationCategoryType` | `public.app-category.music` | 仅 macOS |
| `com.apple.security.app-sandbox` | `true` | 仅 macOS 上架时必需，配 `com.apple.security.network.client` |

**另需确认**：`MinimumOSVersion 26.0`（见 APP-10）、`NSAppTransportSecurity` 只有
`NSAllowsLocalNetworking`（生产是 https，无需放开全局）。

---

## APP-07 证书与 profile

**要做**：`Apple Distribution` 证书 + App Store 分发 profile（`com.jokerhub.orzmusic.apple`），
`bundle.sh --platform iOSDevice` 增加 `--distribution` 分支（或用 APP-02 的 archive 流程）。
**不要**把证书/私钥提交到仓库。

**验收**：`security find-identity -v -p codesigning` 有 Distribution 身份；archive 用该身份签名。

---

## APP-08 / APP-09 商店资料与审核备注

- 截图：6.9" iPhone（1320×2868）、13" iPad（2064×2752）各一套；macOS 视路线而定
- 隐私政策 URL：与 [WEB-03](web.md#web-03-privacy-隐私政策页) 同一份
- 审核备注要写清：
  - 应用默认连 `https://music.jokerhub.cn`（无需登录、无内购），设置里可改服务器
  - 23 种格式的播放路径（哪些原生解码、哪些服务端转码）
  - 如果走 D-02 的「客户端定位」，明确说明曲库由用户配置的服务器提供
- 审核期间保持服务器在线（审核员会真的点播放）

**验收**：App Store Connect 全部必填项为绿；提审后无「缺少信息」退回。

---

## APP-10 最低系统版本

**现状**：`Package.swift` `.iOS("26.0")` / `.macOS("26.0")`，Info.plist `MinimumOSVersion 26.0`。
意味着只有 iOS 26+ 设备能装（发布不到一年的系统版本）。

**决策**：保持（改动 0，受众小）或降到 18/17（要评估 Liquid Glass / 新 API 的可用性回退）。
文档侧的清单项在决策后补「已确认保持 26.0」，避免每次复核都重新讨论。
