# Web 播放回归样本清单

Web 端（`Resources/Public/audio/` + `Resources/Views/player.leaf`）的三条播放策略各有
自己的失败模式。这份清单列出**代表曲目**、预期行为和已知问题，供改播放器 / 升级 SDK
后人工回归与抽样自测。

自动化部分：`make browser-test` 跑 WASM 解码用例（依赖 `keygenmusic/` 子模块夹具），
`make audit-fingerprints` 验证指纹策略。剩下的听觉/交互项需要人工。

## 1. 三条策略的最小验证集

| 策略 | 代表格式 | 预期 | 自动化 |
|---|---|---|---|
| `directFile` | `mp3` / `ogg` / `flac` | `<audio>` 直接播，进度条可拖，切歌无延迟 | `Tests/Browser` |
| `wasmDecode` | `xm` / `mod` / `it` / `s3m` | Worker 解码 → AudioWorklet，首块后立即出声，进度条可拖 | `Tests/Browser` |
| `serverDecode` | `sc68` / 压缩 `wav` | 首次请求服务端转 WAV 并缓存，二次命中秒开 | 手动 + `make decode-hits` |

## 2. 历史问题样本（每次改播放器都过一遍）

| 样本 | 格式 | 行为要求 | 历史问题 |
|---|---|---|---|
| 任意 YM 曲目连续切歌 | `ym` | 连续切 5 首，每首都出声、进度归零、无上一首残音 | Worker ↔ AudioWorklet 的 ring 未清空导致串音 |
| 任意 V2M | `v2m` | 有声且时长 > 60s | `sdInit`/`ConvertV2M` 未跑导致静音 |
| SC68 | `sc68` | 首次稍慢（转码），二次秒开；`decode-hits` 命中 | WAV 缓存键缺 fingerprint 时升级后仍读旧缓存 |
| AdPlug HSC | `hsc` | 有声 | 之前依赖 `/tmp` 落盘，容器/WASM 环境失败 |
| 最长 MO3 | `mo3` | 首块 < 1s，播放不卡 | 整曲解码路径的首播延迟 |
| 最长 XM（约 5.5MB） | `xm` | 首块 < 1s | 整文件 `arrayBuffer` + WASM 输入拷贝的内存峰值 |
| SID | `sid` | 有声；**无进度条** | 无原生 seek，快进不可用 |
| 任意 `wav`（ADPCM/GSM） | `wav` | 走 `serverDecode`，不是 `<audio>` 直放 | WAV 头判定只看扩展名 |

曲目来源：优先用 `Tests/conformance/fixtures/<format>/` 里的文件（CI 与本地一致）；
真实曲库样本用 `GET /api/songs?format=<fmt>&per=1` 取一首即可，不把音频提交到仓库。

## 3. 交互项（无自动化）

| 场景 | 预期 |
|---|---|
| 拖动进度条到 90% | 音频位置跟随，不回到 0，不重复缓冲 |
| 暂停 → 切歌 → 回到上一首 | 位置从 0 开始（不恢复暂停点），无残留 ring |
| 后台标签页播放 | 不被浏览器节流卡死（Worker 时间片） |
| 移动端锁屏 | 媒体会话显示曲名/艺术家，可暂停/下一首 |
| 格式筛选后播放 | 队列 `setFrom` 只包含当前筛选结果 |
| 网络断开后恢复 | 已缓冲段落可继续，恢复后重新拉取不重复入队 |

## 4. 回归记录方式

在 PR 描述里贴下面模板（只贴实际做过的项）：

```text
Web 回归：
- [x] directFile: mp3 播放 / 进度条 / 切歌
- [x] wasmDecode: xm 首块 0.6s，it 拖 90% 正常
- [x] ym 连续切 5 首无串音
- [x] v2m 有声（时长 6:12）
- [x] sc68 首次转码 2.1s，二次 0.2s
- [ ] SID：确认无进度条（预期）
- 备注：…
```
