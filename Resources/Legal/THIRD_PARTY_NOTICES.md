# Third-party notices — OrzMusic Apple 客户端

本应用链接 **OrzAudioCore v1.6.1 `full` profile**（Apple XCFramework），其中静态链接了
以下第三方解码器。整套二进制按 **GPL-3.0-or-later** 分发；应用自身源码也按
GPL-3.0-or-later 提供（见 [`LICENSE`](LICENSE)）。

| 组件 | 格式 | 许可证 |
|---|---|---|
| libopenmpt 0.8.0 | xm, mod, it, s3m, mo3, mtm, fc13, fc14 | BSD-3-Clause |
| game-music-emu 0.6.3 | nsf, spc | LGPL-2.1-or-later |
| libsidplayfp 3.0.2 | sid | GPL-2.0-or-later |
| asap 8.0.1 | sap | GPL-2.0-or-later |
| sc68 | sc68 | GPL-3.0-or-later |
| v2m-player | v2m | Artistic-2.0 |
| ahx2play | ahx, thx | BSD-3-Clause |
| libadplug / libbinio 2.4 | rad, d00, hsc, amd | LGPL-2.1-or-later |
| OrzAudioCore（ABI / dispatch / ym6 / midi / soundmon / lhasa） | 核心 | Apache-2.0 |

完整许可证原文、SBOM 与逐组件说明随上游 release 提供：

- 源码 / tag：<https://github.com/OrzGeeker/OrzAudioCore/tree/v1.6.1>
- Release 资产：<https://github.com/OrzGeeker/OrzAudioCore/releases/tag/v1.6.1>
- 许可证说明：<https://github.com/OrzGeeker/OrzAudioCore/blob/v1.6.1/Docs/licensing.md>

## 分发注意

- GPL-3.0-or-later 要求随二进制提供对应源码与许可证；上游 tag 与
  `script/fetch-decoder-sources.sh` 锁定的第三方源码就是源码提供入口。
- 不包含 C64 kernal/basic ROM；`sid` 只保证 PSID 曲目。
- **App Store 与 GPLv3 存在条款冲突**。在完成合规方案前，不要把 linking full profile
  的构建提交到 App Store；自建分发 / 内测需自行完成 GPL 义务。
- 构建时 SwiftPM 从上游 release 下载 `OrzAudioCore-1.6.1-apple-full.xcframework.zip`，
  checksum 固定在 `Package.swift`；升级 SDK 时同步更新版本、checksum、本文与
  `Docs/11` 的缓存命名空间说明。
