# 许可证清单

`libOrzAudioCore.so` 静态链接了下列组件。每个条目的许可证原文在同目录下。

| 组件 | 格式 | 许可证 | 原文 |
|---|---|---|---|
| OrzAudioCore | C ABI、`ym`(ym6)、`mid`(midi)、`bp`(soundmon) | Apache-2.0 | `OrzAudioCore-LICENSE` |
| lhasa | ym6 的 LHA 解压 | ISC | `lhasa-COPYING.md` |
| libopenmpt | `xm` `mod` `it` `s3m` `mo3` `mtm` `fc13` `fc14` | BSD-3-Clause | `libopenmpt-LICENSE` |
| game-music-emu | `nsf` `spc` | LGPL-2.1-or-later | `game-music-emu-LICENSE` |
| libsidplayfp | `sid` | GPL-2.0-or-later | `libsidplayfp-COPYING` |
| asap | `sap` | GPL-2.0-or-later | `asap-COPYING` |
| sc68 (webaudio68) | `sc68` | GPL-3.0-or-later | `sc68-README-GPL3.txt` |
| v2m-player | `v2m` | Artistic-2.0 | `v2m-player-LICENSE` |
| ahx2play | `ahx` `thx` | BSD-3-Clause | `ahx2play-LICENSE` |
| libadplug / libbinio | `rad` `d00` `hsc` `amd` | LGPL-2.1-or-later | `libadplug-COPYING` / `libbinio-COPYING` |

链接后的 `libOrzAudioCore.so` 整体按 **GPL-3.0-or-later** 分发（GPL-2.0-or-later 与
LGPL-2.1-or-later 组件可按其 "or later" 条款升级到 GPLv3；Artistic-2.0 与
BSD-3-Clause 与 GPLv3 兼容）。

**不包含** C64 kernal/basic ROM：`sid` 只保证 PSID 曲目可播，需要 ROM 的 RSID
曲目由调用方自行处理。
