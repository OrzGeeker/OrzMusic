# EasyIndie 基建复用清单（2026-12-30 调研）

三个基建仓：`EasyIndie/EasyRelease`、`EasyIndie/EasyApple`、`EasyIndie/EasyAndroid`。
本文对照 OrzMusic 当前的构建/发布流程，标出**已经复用**、**可以下沉/复用**、**明确不复用**的部分。

## 三个仓库是什么

| 仓 | 定位 | 关键能力 |
|:--|:--|:--|
| **EasyRelease** | 发布**产物处理**（不构建、只用原生工具、不存凭证） | Apple：`.app/.dmg/.pkg/.zip` 签名 + 公证 + staple + 校验；`apple-ios-export`（`.xcarchive` → ExportOptions → IPA）；`apple-upload`（IPA/PKG 校验并上传 App Store Connect）；`apple-profiles`（ASC API 按 JSON 配置生成 Bundle ID/capability/profile）；`apple-store`（只读 ASC 查询）；`store-readiness`（离线商店文案/图片校验）；`credential-health`（月度证书到期检查）。Android：APK/AAB 校验 + 补签 + manifest；`play-version`（只读 Play versionCode）。reusable workflows：`apple-release.yml` / `android-release.yml`。 |
| **EasyApple** | Apple 无 IDE 开发实践库 + 应用孵化器 | `tools/release.sh`（Conventional Commits → SemVer + version.properties + CHANGELOG + tag）、`doctor.sh`、`new-app.sh`、`handoff-app.sh`、`bundle.sh`、`run-sim.sh`、`run-device.sh`、`ui-dump/ui-scan/ui-assert`（OCR 验收）、`repo-check.sh`；`.agents/skills`（swiftui-pro / swift-concurrency-pro / apple-native-product-design） |
| **EasyAndroid** | Android 真机开发实践沉淀 | `devices.sh` / `device-status.sh` / `ui-dump.sh` / `tv-install.sh` / `gen-keystore.sh`、`store-preflight.sh`（离线商店静态自检）、`release.sh` / `tag-release.sh` / `release-apk.sh`、`easyrelease.sh`（调用 EasyRelease） |

> 生产使用建议 pin 精确 tag 或 SHA（EasyRelease README 明确要求）。
> 跨 owner（`OrzGeeker` 调用 `EasyIndie`）时 `secrets: inherit` 不生效，必须显式映射（见 `android-release.yml` 的注释）。

## 已经落地 / 计划（2026-12-30 更新）

| 项 | 状态 |
|:--|:--|
| Android 发布接 EasyRelease | ✅ 已在用（`android-release.yml`） |
| Apple 导出/上传接 EasyRelease（`apple-ios-export` / `apple-upload`，本地与 CI） | ✅ 已接（`apple-release.yml` + `clients/apple/scripts/{archive,upload,easyrelease}.sh`；删除自维护的 `Config/ExportOptions.plist`） |
| macOS Developer ID 签名 + 公证 + staple | ✅ 已接 `EasyRelease/apple`（有凭据时生效，否则回退 ad-hoc） |
| `store-check.sh` 阈值与 EasyAndroid 同口径 | ✅ `PLAY_MIN_TARGET_SDK` / `CN_MIN_TARGET_SDK`；按 EasyAndroid docs/12，客户端仓保留瘦版自检 |
| 服务端发版脚本（Conventional Commits → SemVer） | ✅ 新增 `script/release.sh`（skip `(apple)`/`(android)` scope，写 `VERSION` + `CHANGELOG.md`，打 `v*` tag）；Android/Apple 侧已有各自 `*-release.sh` |
| `apple-profiles` 配置化管理 | 🟡 配置已备（`clients/apple/Config/profiles.json` + `scripts/profiles.sh`），`--dry-run` 已验；真跑等 ASC API key |
| 本机签名归档 → IPA 导出（`archive.sh` + `apple-ios-export`） | ✅ 2026-12-30 跑通：Apple Distribution 签名 + iOS Team Store profile；`apple-upload` dry-run 通过；真实上传等 ASC Issuer ID |
| `apple-store` / `store-readiness` 提审前检查 | ⬜ 未做（商店资料/截图还没备齐，等 APP-08/09） |

## 已经在复用

- **Android 发布**：`.github/workflows/android-release.yml` 已经 `uses: EasyIndie/EasyRelease/.github/workflows/android-release.yml@android-v0.3.0` —— 密钥还原、产物校验（包名/版本/ABI/签名指纹/AAB 结构）、manifest、Release 都在 EasyRelease；本仓库只留 `publish` job（产品话术 + 源码 tarball）。

## 可以下沉 / 复用（按优先级）

### P0 · Apple 上架链路 —— 本轮新写的脚本正是 EasyRelease 的能力

| 我们现在 | EasyRelease 对应 | 建议 |
|:--|:--|:--|
| `clients/apple/scripts/archive.sh`（`xcodebuild archive` + `-exportArchive`；`Config/ExportOptions.plist`） | `apple-ios-export`（composite action；自己生成 ExportOptions，支持 automatic/manual + ASC key + profiles） | **保留** `xcodebuild archive`（构建属业务仓）；**导出段交给 `apple-ios-export`**，删掉 `Config/ExportOptions.plist` |
| `clients/apple/scripts/upload.sh`（`altool --validate-app/--upload-app`） | `apple-upload`（校验 + 上传 + manifest + dry_run） | 换成 `apple-upload` |
| `APP-07` 手工建 Distribution 证书 / App Store profile | `apple-profiles`（按 JSON 配置 + ASC API 生成）+ `credential-health` | profile 改配置化管理；证书到期有月度检查 |
| `.github/workflows/apple-release.yml`（目前只有 ad-hoc macOS zip，注释写着"之后再接入 EasyRelease"） | reusable `apple-release.yml`（`mode=developer-id` + `notarize` + `staple` + `release`）或 composite `apple` action | macOS 直发版切到 Developer ID + 公证 + staple；发布逻辑复用 |
| 证书/密钥 | 组织统一 secret 名：`APPLE_CERTIFICATE_P12_BASE64` / `APPLE_CERTIFICATE_P12_PASSWORD` / `APPLE_ASC_API_KEY` / `APPLE_ASC_API_KEY_ID` / `APPLE_ASC_ISSUER_ID` | 本仓库 secret 名对齐；跨 owner 显式映射 |
| `APP-08/09` 商店资料 | `apple-store`（ASC 只读查询）+ `store-readiness`（离线文案/图片校验） | 提审前作为前置检查 |

### P1 · Android 侧已有 EasyRelease，但「上架前自检」还有重复

| 我们现在 | EasyAndroid / EasyRelease 对应 | 建议 |
|:--|:--|:--|
| `clients/android/scripts/store-check.sh`（离线商店静态自检） | EasyAndroid `tools/store-preflight.sh`（几乎同源）+ EasyRelease `store-readiness` | 改为 pin EasyAndroid 的 `store-preflight.sh`（或用它替换），避免 targetSdk 门槛等规则两边漂移 |
| `clients/android/scripts/android-release.sh`（本地发版脚本） | EasyAndroid `tools/release.sh` + `tag-release.sh` | 评估替换；至少保持 `android-vX.Y.Z` tag 规范一致（已一致） |

### P2 · 版本/tag（三条线：server `vX.Y.Z`、`android-vX.Y.Z`、`apple-vX.Y.Z`）

现在每次发版都是手工改 `VERSION` / `version.properties` + 手写 CHANGELOG（0.2.0 就是这么发的）。
EasyApple / EasyAndroid 的 `tools/release.sh` 是 **Conventional Commits → SemVer（0.x 保护）→ 改 version 文件 + CHANGELOG → commit → tag**。
建议在本仓库加一层多版本线包装（按 tag 前缀找上一个 tag、作用于对应文件），或直接复用其脚本逻辑。

### P3 · 设备/验收工具（非阻断）

- EasyApple：`doctor.sh`（工具链体检）、`run-sim.sh`、`ui-dump/ui-scan/ui-assert`（截屏 OCR 验收）——我们已有 `run-sim.sh` / `test-ios*.sh`，可评估是否补齐 UI 验收。
- EasyAndroid：`devices.sh` / `device-status.sh` / `ui-dump.sh` / `tv-install.sh` —— Android 真机/电视验收。
- 技能：EasyApple `.agents/skills`（swiftui-pro / swift-concurrency-pro / apple-native-product-design）**已在用户级 `~/.agents/skills` 安装**，本仓库不再复制。

## 明确不下沉 / 不复用

- **服务端 Docker 发布链**（`script/release-{preflight,smoke,upgrade,rollback}.sh`、GHCR 镜像、`release.yml`）——Easy* 不覆盖。
- **业务构建命令**（SwiftPM / xcodebuild / Gradle）——EasyRelease 明确「不做构建」。
- **产品话术 / Release 正文 / 商店截图 / 软著 / APP 备案**——留在本仓库。
- **GPL 合规**（对应源码 tarball、许可页、LIC 台账）——本仓库特有。

## 落地顺序建议

1. Apple iOS 上架链路：`apple-ios-export` + `apple-upload` + `apple-profiles`；`apple-release.yml` 接入 EasyRelease（对齐 secret 名）。
2. macOS 直发版：EasyRelease `apple`（developer-id + notarize + staple）。
3. `store-check.sh` → EasyAndroid `store-preflight.sh`（去重）。
4. 多版本线 `release.sh`（Conventional Commits → SemVer）。
5. 可选：`apple-store` / `store-readiness` 接进提审前检查。

## 未决 / 需要确认

- EasyRelease 的 Apple 侧能力是否覆盖我们「把 `.xcarchive` 从 `xcodebuild archive` 产出的 archive 交给 `apple-ios-export`」的流程（需要看 `docs/ios.md` 的输入契约，以及 `apple-ios-export` 是否接受未签名的 archive）。
- 本仓库是 `OrzGeeker` 下的公开仓库，调用 `EasyIndie` 公共 action 不受限（EasyRelease 是 MIT），但 secrets 必须显式映射。

## 2026-12-31：商店操作下沉落地

`EasyRelease` 新增并发布（`apple-v0.10.0` / `android-v0.6.0` / `play-v0.1.0`）：

- Google Play：`play-publish`（AAB 上传到轨道）、`play-store-listing`（listing + 图片上传）、`play-auth-check`（权限检查）
- Apple：`apple-mas-pkg`（Mac App Store pkg 打包签名）、`asc-versions`（ASC 版本草稿同步）
- `store-readiness` 增加 `tvBanner` 1280×720 与平板/TV 截图校验

本仓库已迁移：

- `clients/android/scripts/upload-play.sh` 委托 EasyRelease `play-publish`（不再依赖 fastlane）
- `clients/apple/scripts/package-macos-appstore.sh` 委托 EasyRelease `apple-mas-pkg`
- `apple-appstore.yml` 使用 EasyRelease `asc-versions`，自维护 `asc-sync-version.mjs` 已删除

`EasyApple` 已有 `tools/easyrelease.sh` + `apple-mas-pkg.sh` / `asc-sync-version.sh` / `asc-upload.sh` 与多版本线 `release.sh` 参数；
`EasyAndroid` 已有 `tools/play-publish.sh` / `play-listing.sh`；`EasyNet` Android release 已改为调用 EasyRelease `play-publish`。
