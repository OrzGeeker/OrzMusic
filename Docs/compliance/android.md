# Android 合规清单

包名 `com.orzmusic.app`（2026-12-30 从 `com.jokerhub.orzmusic.android` 统一改为 `com.orzmusic.app`，与 Apple 端一致），版本 0.9.0（versionCode 900），`targetSdk 36` / `minSdk 29`。
商店资料、截图、图标、`store-check.sh`、GPL 许可入口**已就绪**，详情见
[`clients/android/store/play.md`](../../clients/android/store/play.md) 与
[`clients/android/store/cn.md`](../../clients/android/store/cn.md)——本文只记差距和推进顺序。

## 总览

| ID | 事项 | 状态 | 阻塞 |
|---|---|---|---|
| AND-01 | targetSdk / 64 位 / 包名 / 签名 / GPL 入口 | ✅ | — |
| AND-02 | AAB 首次构建并通过 `store-check.sh` | ⬜ | — |
| AND-03 | release 关闭明文流量 | ⬜ | — |
| AND-04 | 隐私政策托管（与 WEB-03 同一份） | ⬜ | I-03 |
| AND-05 | 数据安全表单 / 内容分级 / 目标受众 | ⬜ | 需 Play Console |
| AND-06 | 前台服务类型声明（`mediaPlayback`） | ⬜ | 需 Play Console |
| AND-07 | Play App Signing 选择 + 密钥备份 | ⬜ | I-04 |
| AND-08 | 内部测试 → 封闭 → 公开 逐级放量 | ⬜ | AND-02/07 |
| AND-09 | 上架后回归（真机从商店安装） | ⬜ | AND-08 |
| AND-10 | 软著证书 | ⛔ | 需申请，1~2 月 |
| AND-11 | **App 备案**（工信部 APP 备案） | ⛔ | 需备案号 |
| AND-12 | 各国内商店开发者账号 + 资质 | ⛔ | 需注册 |

## 机器能验的部分（先跑）

```bash
cd clients/android
./gradlew :app:assembleRelease :app:bundleRelease
ANDROID_SDK_DIR=$HOME/Library/Android/sdk bash scripts/store-check.sh --target play
```

2026-12-02 实测：**8 项通过，2 项失败**，失败原因仅是产物还没构建（找不到
`app-release-signed.apk` / `app-release.aab`）。构建产物出来后再跑一次应全绿。

---

## AND-02 AAB 首次构建

**要做**：`./gradlew :app:bundleRelease`，确认 AAB 内含 `arm64-v8a` + `armeabi-v7a`、已签名（`jarsigner -verify`）、非 debuggable、无 debug 自截图钩子（`UiDumpReceiver` 只在 debug manifest）。

**验收**：`store-check.sh` 0 失败；`unzip -l app-release.aab | grep lib/` 有 4 个 ABI 目录。

---

## AND-03 release 关闭明文流量

**现状**：`app/src/main/AndroidManifest.xml` 里 `android:usesCleartextTraffic="true"`，release 包也开着。生产默认 `https://music.jokerhub.cn`，明文只在自建局域网服务器时才需要。

**要做**：main manifest 去掉该属性（默认 `false`），在 `src/debug/AndroidManifest.xml` 里覆盖为 `true`，保留局域网调试能力。

**验收**：release APK 的 `aapt2 dump xmltree` 无 `usesCleartextTraffic=true`；debug 仍为 true；真机连 `https` 服务器正常播放。

---

## AND-04 隐私政策托管

与 [WEB-03](web.md#web-03-privacy-隐私政策页) 同一份文件、同一 URL。Play 必填，且必须公网可访问、无需登录。

**验收**：Play Console 里填的 URL 200 且内容与仓库副本一致。

---

## AND-05 表单三项

| 表单 | 建议填法 |
|---|---|
| 数据安全 | 无账号/无广告/无分析 SDK；但**搜索词与曲目 ID 会发往用户配置的服务器**。官方实例会记录 IP/UA → 「应用活动 · 应用内搜索历史」如实勾选，声明不共享给第三方 |
| 内容分级（IARC） | 音乐类；无 UGC、无社交、无广告 → 普遍为 3+ 或 12+，按问卷实际填 |
| 目标受众 | 13+，理由：音乐内容、无 UGC |

**注意**：声明与实现必须一致。若以后加统计 SDK，三张表单都要改。

---

## AND-06 前台服务类型声明

**现状**：manifest 已声明 `FOREGROUND_SERVICE_MEDIA_PLAYBACK` + `android:foregroundServiceType="mediaPlayback"` ✅。

**要做**：Play Console「应用内容 → 前台服务」里声明类型并说明用途（后台播放 + 通知栏控制），提供验证步骤。

**验收**：Console 该表单为「已批准」。

---

## AND-07 签名与 Play App Signing

**现状**：本地 `clients/android/release.jks`（`alias.OrzMusic`），`signing-manifest.txt` 记录指纹，CI 从 secrets 还原。

**要做**
1. 注册 Play 时选择 **Play App Signing**：Google 持有 app signing key，本地的 `release.jks` 成为 **upload key**
2. 密钥与口令异地备份（当前只在开发机 + GitHub secrets）
3. 记录 upload key 指纹，之后所有包必须同签名（换签名 = 老用户无法升级）

**验收**：`signing-manifest.txt` 里的指纹与 Console「上传密钥证书」一致。

---

## AND-08 / AND-09 放量与回归

顺序：**内部测试**（自己 + 2~3 台真机）→ **封闭测试**（≥12 人 14 天，Google 对新个人开发者账号的硬要求）→ **公开**。

**AND-09 回归清单**：从商店安装 → 冷启动 → 曲库加载 → mp3 播放 → MOD 流式播放 → 后台播放/通知栏 → 队列 → TV 上 D-pad 全流程。

---

## AND-10 ~ AND-12 国内商店（仅当 D-04 决定进入）

| 项 | 说明 |
|---|---|
| 软著 | 应用名需与软著一致或能说明关系；证书周期 1~2 月，**要提前启动** |
| **App 备案** | 2023-08 起工信部要求，与 ICP 域名备案**是两件事**：需提交主体、App 名称、包名、**签名证书指纹**、所使用域名。通过云服务商/商店协助办理 |
| ICP 备案 | 使用 `jokerhub.cn` 主域名备案号即可；子域名 `music.jokerhub.cn` 无需单独备案（见 [README 的 I-01 说明](README.md)） |
| 各商店账号 | 华为/小米/OPPO/vivo/应用宝/TCL，逐个注册实名，资料项类似 |

> ⚠️ App 备案 与 ICP 备案 别混：前者按**应用**（包名 + 签名）备，后者按**域名**备。
