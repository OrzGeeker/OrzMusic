# Apple 合规清单

版本 0.5.3（build 503），iOS / macOS **26.0 起**，bundle id `com.orzmusic.app`，Team `2N62934Y28`。
归档 → IPA 导出 → ASC 校验上传链路已打通，首次 build 503 已上传到 App Store Connect（状态 `VALID`，
已进 TestFlight 内测组）；提审资料见 APP-08/09。

## 总览

| ID | 事项 | 状态 | 阻塞 |
|---|---|---|---|
| APP-01 | GPLv3 与 App Store 的冲突 | 🟡 **决策：知情接受风险，按 full profile 上架（2026-12-27，方案 B）** | LIC-01/02/03 仍等回信（不再阻塞上架） |
| APP-02 | Xcode 工程 + archive/export 管线 | ✅ 2026-12-30（签名归档 → IPA 导出 → 上传成功） | — |
| APP-03 | AppIcon 改成 asset catalog（`Assets.car`） | ✅ 2026-12-27 | — |
| APP-04 | `PrivacyInfo.xcprivacy`（UserDefaults 必需原因） | ✅ 已存在并随包拷贝 | — |
| APP-05 | 出口合规声明 `ITSAppUsesNonExemptEncryption` | ✅ 已在 bundle.sh | — |
| APP-06 | Info.plist 补齐（DisplayName / 版权 / 分类 / macOS 沙盒） | ✅ 2026-12-31（Developer ID 直发包不启用沙盒；Mac App Store 包启用 App Sandbox + network.client） | — |
| APP-07 | Distribution 证书 + App Store profile | ✅ 2026-12-30（证书 + CI secrets 已配，本机/首次上传通过） | — |
| APP-08 | App Store Connect 资料（截图/备注/隐私 URL） | 🟡 2026-12-30（资料 + 内容版权 + iOS/macOS 截图全部已上传；缺 App Privacy 表单） | — |
| APP-09 | 审核备注：如何验证（默认服务器、首启说明） | ✅ 2026-12-30（iOS/macOS 两条版本均已写入 ASC） | — |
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
`OrzAudioCore-1.6.1-apple-full.xcframework.zip`，full profile 静态链接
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
| LIC-02 | asap 8.0.1 | GitHub issue [pfusik/asap#5](https://github.com/pfusik/asap/issues/5) | ✅ **获批**（2026-12-28，"yes"；已按建议升到 8.0.1） |
| LIC-03 | sc68 2.2.1（含本地改动） | GitHub issue [benjihan/zingzong#2](https://github.com/benjihan/zingzong/issues/2) | 📤 已发，等回复 |
| LIC-04 | webAudio68 包装层（同一份源码树） | Juergen Wothke `info@wothke.ch` | ✅ **获批**（2026-12-11，"Fine by me"，附条件 LIC-03） |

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

### 2026-12-27 实施（决策 A(a) + MainActor 对齐）

- **决策 A(a)**：`Package.swift` 保留可执行 target；Xcode app target（`OrzMusicApp`，`PRODUCT_NAME=OrzMusic`）
  用 `syncedFolder` 直接编译 `Sources/OrzMusic`，业务库走本地包（新把 `OrzMusicNative` 暴露为 library product）。
  这样 `swift build` / `bundle.sh` 的开发流程不变。
- **决策 B（并发对齐）**：`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` + `SWIFT_APPROACHABLE_CONCURRENCY = YES`
  （等价于 `NonisolatedNonsendingByDefault`、`InferIsolatedConformances`、`GlobalActorIsolatedTypesUsability`、
  `DisableOutwardActorInference`、`InferSendableFromCaptures` 五个 upcoming feature）。
  `Package.swift` 升到 `swift-tools-version: 6.2`，给 `OrzMusic` target 加 `.defaultIsolation(MainActor.self)`
  + 同样 5 个 upcoming feature。**语言模式仍是 Swift 5**（`SWIFT_VERSION: 5.0`，与 SwiftPM 实际
  `-swift-version 5` 一致；Xcode 27 模板默认也是 5.0）。迁 Swift 6 语言模式是另一件事。
- 新增文件：
  - `clients/apple/project.yml`（XcodeGen；`sources: type: syncedFolder`、本地包依赖、现代默认构建设置）
  - `clients/apple/scripts/gen-project.sh`（从 `version.properties` 注入 `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` 后 `xcodegen generate`；`.xcodeproj` 不入库）
  - `clients/apple/Config/Info.plist`（**只放没有 `INFOPLIST_KEY_` 对应项的键**：`UIBackgroundModes`、`NSAppTransportSecurity`）
  - `clients/apple/Config/ExportOptions.plist`（`method=app-store-connect`、`signingStyle=automatic`、
    `manageAppVersionAndBuildNumber=false`）
  - `clients/apple/scripts/archive.sh`（`gen-project.sh` → `xcodebuild archive` → `-exportArchive`；
    支持 `ASC_KEY_PATH/ASC_KEY_ID/ASC_ISSUER_ID` 走 API key + `-allowProvisioningUpdates`）
  - `clients/apple/scripts/upload.sh`（`xcrun altool --validate-app` / `--upload-app` + `--apiKey/--apiIssuer`）
  - `scripts/test.sh` 加一段配置守卫（syncedFolder / GENERATE_INFOPLIST_FILE / INFOPLIST_KEY_* /
    MainActor 对齐 / ExportOptions method / 三个脚本可执行）。
- **实测**（本机 Xcode 27.3）：
  - `xcodebuild build -scheme OrzMusicApp -destination 'generic/platform=iOS Simulator'` → BUILD SUCCEEDED；
    产物含 `Assets.car`、`PrivacyInfo.xcprivacy`，Info.plist 为生成式（检查通过：`CFBundleShortVersionString 0.5.3`、
    `CFBundleVersion 503`、`CFBundleIconName AppIcon`、`ITSAppUsesNonExemptEncryption false`、`UIBackgroundModes audio`）。
  - `xcodebuild archive ... CODE_SIGNING_ALLOWED=NO` → **ARCHIVE SUCCEEDED**（未签名），
    `.xcarchive` 里 `DTPlatformName=iphoneos`、`CFBundleSupportedPlatforms=[iPhone]`，图标/隐私清单齐全。
  - 签名归档 + 导出 + 上传未跑（需要 App Store profile 或 API key；见 APP-07）。

**2026-12-30 接入 EasyRelease**（与 Android 侧同一套发布基建）：

- 导出/IPA 与上传下沉到 `EasyIndie/EasyRelease`（pin `apple-v0.9.0`）：
  `apple-ios-export`（自生成 ExportOptions，替代我们的 `Config/ExportOptions.plist`，已删除）
  与 `apple-upload`（验证 + 上传）；本地 `scripts/archive.sh` / `scripts/upload.sh` 通过
  `scripts/easyrelease.sh`（克隆固定 tag）委托同一批脚本，CI 直接 `uses` action。
- `.github/workflows/apple-release.yml` 重写：`meta`（tag 校验）→ `macos`（bundle + 有凭据时
  `EasyRelease/apple` Developer ID 签名+公证+staple，否则 ad-hoc）→ `ios`（导入 Apple Distribution
  `.p12` + ASC API key → `gen-project.sh` → `xcodebuild archive`（自动签名 + API key）→
  `apple-ios-export` → `apple-upload` → IPA 附到 Release）。未配置凭据时 iOS job 给出 notice 并跳过，不失败。
- `Apple Distribution` 证书本机已有；CI 需要配置的 secrets 见 workflow 头部注释
  （`APPLE_CERTIFICATE_P12_BASE64` / `APPLE_DISTRIBUTION_P12_BASE64` / `APPLE_ASC_API_KEY*` 等，
  跨 owner 必须显式映射）。
- 服务端发版脚本 `script/release.sh`（Conventional Commits → SemVer，VERSION + CHANGELOG + `v*` tag，
  skip `(apple)`/`(android)` scope 的提交）；`clients/android/scripts/store-check.sh` 的 targetSdk
  门槛改成 `PLAY_MIN_TARGET_SDK` / `CN_MIN_TARGET_SDK` 可覆盖（与 EasyAndroid `store-preflight.sh` 同名，
  判据仍以 EasyAndroid docs/11 为准，按 docs/12 客户端仓保留瘦版）。

**2026-12-30 本机首次跑通签名归档 → IPA 导出**（凭据来自本机共享 Apple 证书库）：
- `scripts/archive.sh` 现在总带 `-allowProvisioningUpdates`（没配 ASC API key 时走本机 Xcode 已登录账号）；
- `archive` → `apple-ios-export`（EasyRelease，automatic 签名）→ **EXPORT SUCCEEDED**，产出 3.0 MB
  `OrzMusic.ipa`，`codesign` 显示 `Authority=Apple Distribution: Zhizhou Wang (2N62934Y28)`，
  内嵌 `iOS Team Store Provisioning Profile: com.orzmusic.app`；
- `apple-upload` dry-run 通过（manifest 记录了 ipa 的 sha256）。
- 仍需 ASC **Issuer ID** 才能真实上传；CI 侧还需把 `.p12` + 口令 + API key 写入仓库 secrets。

**2026-12-30 首轮 `altool --validate-app` 结果**：ASC API key + Issuer ID 认证通过（API 能列出团队现有 app），
bundle id `com.orzmusic.app` 也已在开发者账号里（Xcode 自动签名时创建），但
**App Store Connect 里还没有这个 app 的记录** →
`Unable to find Apple ID for Bundle ID 'com.orzmusic.app' on platform 'iOS App'. Either create this app in App Store Connect first`。
App Store Connect API 不支持创建 app 记录，需在网页端 **我的 App → + → 新建 App** 手动建（平台 iOS、
套装 ID `com.orzmusic.app`、SKU 自定、名称 `OrzMusic`），建好后重跑 `scripts/upload.sh` 即可上传。

**2026-12-30 bundle id 统一为 `com.orzmusic.app`**（原 Android 用 `com.jokerhub.orzmusic.android`、
Apple 用 `com.jokerhub.orzmusic.apple`）：
- 开发者账号：新建 `com.orzmusic.app`（UNIVERSAL），删除旧的 `com.jokerhub.orzmusic.apple`（无已上传构建）；
- 本机重新 `archive.sh`（自动签名创建了 `iOS Team Store Provisioning Profile: com.orzmusic.app`）→
  EXPORT SUCCEEDED，IPA 的 `CFBundleIdentifier=com.orzmusic.app`，Apple Distribution 签名；
- Android 同步改为 `com.orzmusic.app`（applicationId + namespace + Kotlin 包名 + 测试/fixture 路径），
  `:app:compileDebugKotlin` / `:app:testDebugUnitTest` 通过，合并后 manifest package=`com.orzmusic.app`；
- **APP-08 建 App 记录时套装 ID 要选 `com.orzmusic.app`**（不是旧值）；CI secrets 里的证书/profile 会在下次
  `apple-v*` tag 时按新 id 自动生成。

**2026-12-30 App Store Connect app 记录已建 → 首次上传成功**：
- App 记录：`OrzMusic`，bundle `com.orzmusic.app`，SKU `com.orzmusic.app`，App ID `6853846748`
  （iOS / macOS 版本草稿 `1.0`，`PREPARE_FOR_SUBMISSION`；主语言 `zh-Hant`）。
- 本机 `scripts/upload.sh`（EasyRelease `apple-upload`）：`VERIFY SUCCEEDED` →
  `UPLOAD SUCCEEDED`，delivery UUID `0d69eeb8-1c50-4a35-80b6-44d7466ec07b`；
  约 2 分钟后 ASC 显示 build `503`（pre-release version `0.5.3`，platform IOS）
  `processingState=VALID`，`buildAudienceType=APP_STORE_ELIGIBLE`，`minOsVersion=26.0`。
- 顺带修了 4 个脚本里 `$VAR（`/`$VAR。` 全角字符紧贴变量名导致的 `unbound variable`
  （`upload.sh`、`bundle.sh`、`apple-release.sh`、`test-ios-stress.sh`、`easyrelease.sh`）。
- 版本已对齐（2026-12-30）：把 ASC 的 iOS / macOS 两条版本草稿的 `versionString`
  从 `1.0` 改成 `0.5.3`（与 build 的 `CFBundleShortVersionString` 一致），两条都是
  `PREPARE_FOR_SUBMISSION`；后续每次发版要保持 `version.properties` 与 ASC 版本号一致。
- CI secrets（`APPLE_CERTIFICATE_P12_*` / `APPLE_DISTRIBUTION_P12_*` / `APPLE_ASC_*` +
  var `MACOS_SIGNING_IDENTITY`）已写入 `OrzGeeker/OrzMusic`，后续 `apple-v*` tag 可直接跑同一流程。

**2026-12-30 TestFlight 内部测试已配置**（ASC API）：
- Test Information：`betaAppLocalizations` zh-Hans / en-US（feedbackEmail `824219521@qq.com`、
  privacyPolicyUrl `https://music.jokerhub.cn/privacy`、测试说明）；
- 内部测试组「内测」（`isInternalGroup=true`，id `71fd938a-0cc9-484f-99ee-2385617e47df`），
  已挂 build `503`；内部测试员 2 人（`824219521@qq.com`、`wangzhizhou2015@qq.com`，状态 INVITED）。
- 注：跨 app 复用旧 `betaTester` 记录会 409，需用 `POST /v1/betaTesters` 建新的并挂组。

**还差**：正式提审（截图/年龄分级/内容版权/审核备注等 APP-08/09 项）。

### 2026-12-27 现代做法调研（依据：本机 Xcode 27.3 自带模板 + XcodeGen 2.46 实测）

> 目的：避免沿用 Xcode 12/13 时代的老写法（逐文件 pbxproj、手写整份 Info.plist、多尺寸 AppIcon）。

**1. 工程格式 —— synchronized folders（buildable folders）**

- Xcode 16 起新项目用 `PBXFileSystemSynchronizedRootGroup`（pbxproj `objectVersion = 77`）：
  工程只引用**目录**，不再逐个文件列 `PBXBuildFile`；新增文件不用改工程文件。
  Xcode 26 release notes 仍列有它的修复条目，说明是当前主推。
- 实测 XcodeGen 2.46：`sources: - path: Sources/OrzMusic, type: syncedFolder`
  → 生成 `objectVersion = 77` + `PBXFileSystemSynchronizedRootGroup`，`xcodebuild -list` 可读。
- **结论**：`project.yml`（XcodeGen）生成，用 `syncedFolder`，不手写 pbxproj、不逐文件列。

**2. Info.plist —— 生成式 + `INFOPLIST_KEY_*`**

Xcode 27 的 iOS/macOS App Base 模板：
- `GENERATE_INFOPLIST_FILE = YES`，常用键走 `INFOPLIST_KEY_*` 构建设置
  （如 `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone`、`INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents`、
  `INFOPLIST_KEY_NSHumanReadableCopyright`、`INFOPLIST_KEY_LSApplicationCategoryType`…）；
- 只有没有 `INFOPLIST_KEY_` 对应的键才放进一个**小** `Info.plist`（`INFOPLIST_FILE` 指向它，如 `UIBackgroundModes`、`UILaunchScreen`）。
- 现状：`scripts/bundle.sh` 用 heredoc 手写整份 Info.plist（20 个键）→ 应改为：Xcode 工程生成 + 小 Info.plist 只放剩余键。

**3. 新建 App target 的默认构建设置（Xcode 27 模板原值）**

| 设置 | 值 | 说明 |
|---|---|---|
| `ENABLE_USER_SCRIPT_SANDBOXING` | `YES` | 脚本阶段沙盒（现代默认） |
| `LOCALIZATION_PREFERS_STRING_CATALOGS` | `YES` | 字符串目录 |
| `STRING_CATALOG_GENERATE_SYMBOLS` | `YES` | 为字符串目录生成符号 |
| `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` | `YES` | 为资产生成 Swift 符号（如 `Image(.appIcon)`） |
| `ASSETCATALOG_COMPILER_APPICON_NAME` | `AppIcon` | |
| `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME` | `AccentColor` | 模板默认 |
| `SWIFT_APPROACHABLE_CONCURRENCY` | `YES` | Swift 6.2 可接近并发 |
| `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` | `YES` | 成员导入可见性 |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | `MainActor` | **App Base 模板默认**；与 SwiftPM 目前未设不一致，需对齐决策 |
| `TARGETED_DEVICE_FAMILY` | `1,2` | iPhone + iPad |
| `IPHONEOS_DEPLOYMENT_TARGET` | `latest_iphoneos` | 本项目保持 26.0（APP-10） |
| `VALIDATE_PRODUCT` | `YES`（Release） | |

**4. AppIcon 写法（新）**

Xcode 27 模板的 `AppIcon.appiconset/Contents.json` 是**单张 1024×1024 universal（`platform: ios`）**，
另可选 `dark` / `tinted` 外观变体（iOS 18+ 深色/着色图标）。
本仓库当前是 12 项多尺寸老写法（我们 12-27 刚搬进 asset catalog）→ 应改成单 1024（+ 生成 dark/tinted 可选）。

**5. 签名 / 归档 / 上传（现代流程）**

- 签名：`CODE_SIGN_STYLE = Automatic` + `DEVELOPMENT_TEAM = 2N62934Y28`；CI 用 App Store Connect API key：
  `xcodebuild -allowProvisioningUpdates -authenticationKeyPath … -authenticationKeyID … -authenticationKeyIssuerID …`
- 归档：`xcodebuild archive -scheme OrzMusic -destination 'generic/platform=iOS' -archivePath build/OrzMusic.xcarchive`
- 导出：`xcodebuild -exportArchive -exportOptionsPlist ExportOptions.plist`；
  Xcode 15+ **`method` 用 `app-store-connect`**（旧的 `app-store` 已废弃）。
- 上传：`xcrun altool --upload-app -f … --apiKey … --apiIssuer …` 仍可用（本机 Xcode 27.3 altool 27.30.2）；
  或 `-exportOptionsPlist` 里 `destination = upload` 一步到位。**macOS 公证用 `xcrun notarytool` + `xcrun stapler`**（altool 公证已废弃）。
- 现状：`scripts/bundle.sh` 是 `swift build` + 手工拷 `.app` + `codesign`，没有 archive 管线。

**6. 与现有结构相关的两个待定决策**

- **App target 源码归属**：`Sources/OrzMusic` 现在只被 SwiftPM executable target 用（测试不 import OrzMusic 模块）；
  Xcode app target 可以直接用 `syncedFolder` 指向 `Sources/OrzMusic`。要决定：
  (a) `Package.swift` 保留 executable target（`swift build`/`bundle.sh` 继续能用，但同一份源码编译两遍、两套并发默认）；
  (b) 把 app 源码从 SwiftPM 迁到 Xcode project 专属（`swift build` 不再构建 app，`bundle.sh`/`test.sh` 改为 xcodebuild）。
- **并发默认对齐**：Xcode 27 App target 默认 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` + `SWIFT_APPROACHABLE_CONCURRENCY = YES`；
  我们的 `Package.swift` 是 `swift-tools-version: 6.0`（Swift 6 模式）、未设默认隔离。两边不一致会导致
  `swift build` 与 `xcodebuild` 行为分叉。要么两边都设 `defaultIsolation(MainActor.self)`（需升 tools 6.2），要么两边都不设。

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
| `NSHumanReadableCopyright` | `Copyright © 2026 Joker Hub. GPL-3.0-or-later.` | 商店与「关于」显示 |
| `LSApplicationCategoryType` | `public.app-category.music` | 仅 macOS |
| `com.apple.security.app-sandbox` | MAS 包启用 | `Config/OrzMusic-macOS.entitlements`：Mac App Store 包启用 App Sandbox + `network.client`；Developer ID 直发包保持不启用 |

**状态（2026-12-30）**：✅ 已落地。iOS 上架工程在 `clients/apple/project.yml` 用
`INFOPLIST_KEY_*` 生成显示名/版权/出口合规；macOS 由 `clients/apple/scripts/bundle.sh`
写入对应键。`clients/apple/scripts/test.sh` 守卫这些字段。

**另需确认**：`MinimumOSVersion 26.0`（见 APP-10）、`NSAppTransportSecurity` 只有
`NSAllowsLocalNetworking`（生产是 https，无需放开全局）。

---

## APP-07 证书与 profile

**要做**：`Apple Distribution` 证书 + App Store 分发 profile（`com.orzmusic.app`），
`bundle.sh --platform iOSDevice` 增加 `--distribution` 分支（或用 APP-02 的 archive 流程）。
**不要**把证书/私钥提交到仓库。

**当前状态（2026-12-30）**：
- 本机已有 `Apple Distribution: Zhizhou Wang (2N62934Y28)` 证书；
- profile 配置化管理已备：`clients/apple/Config/profiles.json`（bundle `com.orzmusic.app`，
  生成 iOS App Store 与 Developer ID 两个 profile）+ `clients/apple/scripts/profiles.sh`
  （委托 EasyRelease `apple-profiles`；`--dry-run` 无需凭据，已验过 plan manifest）。
  真跑需要 `ASC_KEY_PATH/ASC_KEY_ID/ASC_ISSUER_ID` + `APPLE_SIGN_SHA1`；
- CI 需要配置的 secrets（`apple-release.yml` 头部注释）：`APPLE_DISTRIBUTION_P12_BASE64` /
  `APPLE_DISTRIBUTION_P12_PASSWORD`（iOS 归档 + macOS App Store app 签名）、
  `APPLE_MAC_INSTALLER_P12_BASE64` / `APPLE_MAC_INSTALLER_P12_PASSWORD`（Mac App Store `.pkg` 签名）、
  `APPLE_CERTIFICATE_P12_BASE64` / `APPLE_CERTIFICATE_P12_PASSWORD`（macOS Developer ID + 公证）、
  `APPLE_ASC_API_KEY` / `APPLE_ASC_API_KEY_ID` / `APPLE_ASC_ISSUER_ID`（公证 / profile / 上传）。
 - `apple-appstore.yml` 在 `apple-v*` tag 上构建 Mac App Store `.pkg`（`scripts/package-macos-appstore.sh` 委托 EasyRelease `apple-mas-pkg`），
  用 `apple-profiles` 生成 `MAC_APP_STORE` profile，并以 `apple-upload` 上传 ASC（平台 `osx`）。
  `workflow_dispatch` 可指定 `version` + `release_tag` 补传已发布版本；ASC 的 iOS/macOS
  `PREPARE_FOR_SUBMISSION` 版本草稿由 EasyRelease `asc-versions` 对齐到目标版本。

**验收**：`security find-identity -v -p codesigning` 有 Distribution 身份；archive 用该身份签名。

---

## APP-08 / APP-09 商店资料与审核备注

**2026-12-30 ASC API 已配（App ID `6853846748`）**：

| 项 | 值 |
|---|---|
| 主分类 | `MUSIC`（音乐） |
| 年龄分级 | **4+**（全部内容项 NONE/false，与 EasyNet 同口径） |
| 版权 | `2026 Joker Hub`（iOS / macOS 两条版本） |
| 隐私政策 URL | `https://music.jokerhub.cn/privacy` |
| 应用信息本地化 | `zh-Hant` / `zh-Hans` / `en-US`（名称 OrzMusic + 副标题 + 隐私 URL） |
| 版本本地化 | 两条版本 × 三语：描述、关键词、支持/营销 URL、推广文案 |
| 审核备注 | 两条版本均写入：默认服务器 `https://music.jokerhub.cn`、无需登录/无内购、首页点曲即播、23 种格式路径、设置可改服务器、审核期间服务器在线、隐私与许可 URL；联系人 `824219521@qq.com` |

**截图（2026-12-30）**：
- 本地源文件在 `clients/apple/store/screenshots/`：iPhone 18 Pro Max / iOS 27.2 模拟器
  `ios-6.9-home.png`、`ios-6.9-sidebar.png`（1320×2868）；iPad Pro 13" / iOS 27.2 模拟器
  `ipad-13-home.png`（2064×2752）；macOS 客户端 `macos-desktop-home.png`（2560×1600，1280×800@2x 窗口）。
- 已上传到 ASC iOS 版本的三个语言本地化（zh-Hant / zh-Hans / en-US）：
  `APP_IPHONE_67` 2 张 + `APP_IPAD_PRO_3GEN_129` 1 张（ASC API 的 `APP_IPHONE_67` 接受 1320×2868）。
- 已上传到 ASC macOS 版本的三个语言本地化（zh-Hant / zh-Hans / en-US）：
  `APP_DESKTOP` 1 张（`macos-desktop-home.png`）。

**内容版权声明**：已设 `contentRightsDeclaration = USES_THIRD_PARTY_CONTENT`（默认实例/自建服务器可访问第三方音乐内容）。

**仍缺**：
- App Privacy 表单（App Store Connect API 不提供该接口，需网页端填写：无账号/无广告/无分析 SDK；服务端会记录 IP/UA）。

**审核期间保持服务器在线**（审核员会真的点播放）。

---

## APP-10 最低系统版本

**现状**：`Package.swift` `.iOS("26.0")` / `.macOS("26.0")`，Info.plist `MinimumOSVersion 26.0`。
意味着只有 iOS 26+ 设备能装（发布不到一年的系统版本）。

**决策**：保持（改动 0，受众小）或降到 18/17（要评估 Liquid Glass / 新 API 的可用性回退）。
文档侧的清单项在决策后补「已确认保持 26.0」，避免每次复核都重新讨论。
