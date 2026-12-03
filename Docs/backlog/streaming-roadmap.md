# 真流式播放路线图（PCM 流 / 渐进起播）

状态：**评估完成（2026-12-03）：不做全面流式**。曲库体积分布决定了收益落在极少数
大文件上，服务端解码只保留为「本机播不了」的兜底。下面的阻塞项清单保留下来，
供将来只对窄场景（大文件 / 局域网）启用时参考。

## 0. 为什么不做（先看数据）

### 0.1 曲库体积分布（生产 5533 首实测）

| 指标 | 值 |
|:--|--:|
| p50 | **40KB** |
| p90 | 355KB |
| p99 | 1457KB |
| max | 5378KB（xm） |

| 体积区间 | 曲目数 | 占比 |
|:--|--:|--:|
| < 100KB | 4109 | **74.3%** |
| 100–500KB | 1026 | 18.5% |
| 500KB–1MB | 277 | 5.0% |
| > 1MB | 121 | **2.2%**（其中 xm 98、it 20、mod 2、v2m 1） |

### 0.2 流式到底能省多少

当前首播 = **下载** + **解码器 open** + 首块 PCM。实测（Android TV，median 356ms）：

| 阶段 | 典型值 |
|:--|:--|
| `rawFor` 命中缓存 | ~1ms |
| `rawFor` 未命中 | 25–80ms（冷启动 196–507ms） |
| 解码器 open | 1–41ms，sc68 618ms / xm 121ms |
| open → 首块 PCM | 3–25ms |

服务端流式能省掉的只有「下载」这一段，而且要多付 1–2 个 RTT（元数据 + 建流）：

| 场景 | 现在 | 改流式后 | 净收益 |
|:--|:--|:--|:--|
| 40KB（74% 的曲目） | 下载 25–80ms | 省掉下载，但多 RTT + 服务端 open | **≈0，甚至更慢** |
| 355KB（p90） | 100–300ms | 首块即可出声 | 50–200ms |
| 5.4MB（0.1%） | 数秒 | 首块 < 500ms | 明显 |

结论：**对 74% 的曲目没有收益**，对 92% 的曲目收益 < 200ms；真正需要的只是那
2.2% 的大文件。而大文件的成本可以用「预热」解决（下一首已经提前落盘），
不必引入一条新的解码路径、服务端 CPU 开销与三端一致性风险。

### 0.3 产品决定（2026-12-03）

- **服务端解码只做兜底**：本机解不了（缺解码器 / 压缩 WAV 等）才走 `serverDecode`，
  不因为「性能」而主动选择服务端解码。
- **不做全面流式**：客户端继续「整段 raw + 本地解码」，靠预热（raw + 解码器）
  和连接复用压延迟。
- 编码流（Opus/AAC）也不再评估：它会让客户端回到平台播放器，丢掉 subsong 与
  样本级 seek，且服务端 CPU 成本不可控。

### 0.4 已知偏离（W-1 已修，2026-12-03）

| ID | 现象 | 说明 |
|:--|:--|:--|
| **W-1** | Web 端把 `sc68` 直接交给服务端 WAV。`AudioFormat.playStrategy` 里 `sc68` 标注为 `serverDecode`，理由写的是「68K 模拟在 WASM 里极慢」 | 这是「因为慢」而不是「因为不能」选择服务端解码，与 0.3 的决定冲突。**实测这条理由已经过期**（见下），应改成本地优先 + 失败兜底 |

**W-1 实测（2026-12-03，`Resources/Public/audio/orz_audio.wasm`，Node + 6 首真实 sc68）**

| 文件 | open | 渲染 60s 音频 |
|:--|--:|--:|
| LEGEND - Dynamite Dick intro_1 | 210ms | 5ms |
| LEGEND - Dynamite Dick intro_2 | 231ms | 3ms |
| SCOOPEX - Logical Preview intro | 149ms | 2ms |
| SCOOPEX - Crash Landing intro | 107ms | 2ms |
| SCOOPEX - Race Driving +5 trn | 166ms | 2ms |
| SCOOPEX - Exectutioner Playable Preview | 113ms | 2ms |

结论：WASM 里的 sc68 是「open 时一次性解码、之后几乎零成本」，**不是逐帧模拟 68k**，
所以 `AudioFormat.swift` 里那条注释已经不成立。

**已完成第 1、3、4 步**（2026-12-03）；第 2 步（卡顿看门狗）**未做**，留作后续：
目前只有「解码报错 → 回落并记住该格式」，没有「能解但卡」的检测 —— 需要在真机上
先量出 sc68 的 under-run 基线，才知道阈值该定多少。

1. `player.js` 把 `playStrategy` 当**能力提示**：`serverDecode` 且本地 WASM 支持该格式时
   先走 `_playWasm`，失败才落到 `/stream`；
2. ~~加看门狗~~（**未做**）：需要先量 under-run 基线，否则阈值只能拍脑袋；
3. `AudioFormat.playStrategy` 的 `sc68` 改回 `wasmDecode`，让服务端预热逻辑不再为
   sc68 生成 WAV 缓存（`DecodeCacheWarmupService` 只预热 `serverDecode` 格式）；
4. 门禁：`Tests/Browser` 加一条「`serverDecode` + WASM 支持 → 走 wasm 路由」的断言。

配套测试改动：`Tests/AppTests/AppTests.swift` 的 `testPlayStrategy`（sc68 → `wasmDecode`）、
`DecodeCacheWarmupServiceTests` 的 serverDecode 样例由 sc68 换成 wav。

改动本身：`Tests/Browser/play-strategy.test.mjs`（4 例）、`Tests/AppTests/AppTests.swift`
的 `testPlayStrategy`（sc68 → `wasmDecode`）、`DecodeCacheWarmupServiceTests` 的
serverDecode 样例从 sc68 换成 wav。

---

# 附录：如果将来只对窄场景启用

以下内容**暂不实施**，仅在「大文件 / 局域网」场景重新开启时使用。

## A.1 定义

现状（三端一致）：

```
GET /api/songs/{id}/raw  ──► 整段下载落地（或内存）
                              └─► orz_decoder_create_memory(data, len)
                                   └─► 本地 ring buffer ──► 平台 sink
```

起播时间 = **整段下载** + **解码器 open**。二者都与文件大小/CPU 绑定。

真流式要达成的判据（顺序即优先级）：

| 指标 | 现状（实测） | 真流式目标 |
|:--|:--|:--|
| 起播与文件大小解耦 | 否（5.4MB 的 xm 要整段下完） | 是：首块 PCM 到达即出声 |
| TTFB（点播到出声） | Apple 36ms / Android TV 356ms（median） | < 150ms（局域网）/ < 400ms（公网） |
| 大文件（>1MB）起播 | 1–3s | 与 50KB 文件相同量级 |
| under-run 率 | 无此概念（本地文件） | < 0.1%（2 秒缓冲） |

## A.2 决定性结论：客户端解不了「半截文件」

所有解码后端 open 时都要求**完整输入**，代码位置：

| 后端 | open 调用 | 位置 |
|:--|:--|:--|
| libopenmpt（xm/mod/it/s3m/mo3/mtm/fc13/fc14） | `safe_openmpt_create(data, len)` → `openmpt_module_create_from_memory` | `Sources/OrzAudioKitCXX/openmpt/openmpt_impl.c:33` |
| gme（nsf/spc/ym/bp/…） | `safe_gme_open_data(data, len, …)` | `Sources/OrzAudioKitCXX/gme/gme_impl.c:36` |
| sidplayfp（sid） | `player->load(tune)`（tune 由整段内存构造） | `Sources/OrzAudioKitCXX/sidplayfp/sidplayfp_impl.cpp:71` |
| sc68 | `api68_load_mem(api, source, source_len)` | `Sources/OrzAudioKitCXX/sc68/sc68_impl.c:108` |

也就是说：

- **模块 / 芯片 / 合成格式无法「边下边解」**：模式表、样本表、子歌目录分散在文件任意位置，
  解析器必须能随机访问完整数据。
- 能真流式的只有**容器音频**（mp3/ogg/flac/m4a），而它们本来就交给平台播放器
  （`directFile`），不需要我们做任何事。

所以「真流式」在这个项目里的唯一形态是：
**服务端解码 → 增量输出 → 客户端边收边播**。

> 上一轮把这条结论记在 `Docs/performance.md` 里（「边下边解为什么不是答案」），
> 客户端的低延迟改用「预热 raw + 预热解码器」来拿。

## A.3 分叉：裸 PCM 还是编码流（ADR-001，已按 0.3 否决编码流）

| 方案 | 带宽 | 客户端实现 | 能力影响 |
|:--|--:|:--|:--|
| 裸 f32 PCM 48k stereo | 384 KB/s（1.4GB/h） | 复用 `PCMStream` + ring，改动小 | 保留样本级 seek / subsong |
| 裸 s16 PCM 48k stereo | 192 KB/s（700MB/h） | 同上 + 格式协商 | 同上 |
| Opus 64kbps | ~8 KB/s | 直接 `AVPlayer`/`ExoPlayer`/`<audio>` | 失去 subsong 精细控制（可另发元数据） |
| AAC 128kbps | ~16 KB/s | 同上 | 同上 |

要点：

- 裸 PCM 在公网/移动网络**不可接受**（每小时 0.7–1.4GB）。它只在局域网、桌面、或
  「与曲库同机」的场景合理。
- 编码流把带宽降到十几 KB/s，客户端还能直接回到平台播放器 —— 但这等于**放弃
  客户端原生解码能力**（seek 粒度、subsong、统一的 5 段声场），也把 CPU 全压到服务端。
- 这与已经做出的产品决定（「不使用服务端解码作为 App Store 妥协方案」）不冲突：
  那条否决的是**为了过审**牺牲原生播放；这里讨论的是**为了延迟**加一条可选路径。

**建议**：ADR-001 先只批准「裸 PCM，局域网/桌面优先」，把编码流留作 P3 评估。
理由是 P1 阶段的改动全部可复用（元数据、seek 语义、错误处理、观测），换传输格式
只换最外面一层。

## A.4 阻塞项清单

编号规则：`S`=服务端、`K`=SDK、`C`=客户端、`T`=测试门禁、`A`=ADR。

### A.4.1 服务端

| ID | 现状 | 影响 | 方案 | 估算 |
|:--|:--|:--|:--|:--|
| **S-1** | `/api/songs/:id/stream` 的 `serverDecode` 分支是「整首解成 WAV 落盘 → `asyncStreamFile`」（`Sources/App/Controllers/SongController.swift:190`），完全不是增量 | 服务端路径根本不是流式，`?start_ms` 也无从谈起 | 新端点 `GET /api/songs/:id/pcm?rate=&subsong=&start_ms=`，用 Vapor `Response(body: .init(stream:))` 逐块写 f32/s16；渲染块 2048–4096 帧 | 3–4 天 |
| **S-2** | 无并发上限；一个 4863 首的库多人同时解码会打满 CPU | 打开流式端点后必然的故障点 | 全局/每 IP 并发信号量 + 超限降级到 `/raw`（客户端已有 raw 路径）；单流最长时长兜底 | 1 天 |
| **S-3** | PCM 体积巨大（48k f32 ≈ 1.4GB/h），`DecodedCacheFileLease` 那套「整首 WAV + 引用计数」不适用 | 不能照抄现有缓存 | 只做**进程内短 TTL 片段缓存**（例如最近 30 秒）或不缓存；raw 缓存保持不变 | 1–2 天 |
| **S-4** | seek 未定义 | 进度条拖动无实现依据 | P1 走简单版：`?start_ms=` 重开流（服务端 open + 渲染快进）；P2 再评估 HTTP Range 到 PCM 字节偏移 | 1 天（简单版） |
| **S-5** | 时长 / 采样率 / subsong 目录目前由客户端 open 解码器获得 | 流式下客户端没有解码器，UI 没有数据 | 响应头带 `X-Orz-Duration-Ms` / `X-Orz-Sample-Rate` / `X-Orz-Channels` / `X-Orz-Caps`，或先调 `GET /api/songs/:id/decode-info`（可缓存）。**头必须先于 body**，即服务端要先 open 再发头 | 1 天 |
| **S-6** | subsong 切换靠本地重新 open | 流式下要重连 | 同 S-4：切子歌 = 换流（`?subsong=`），客户端保持位置 0 | 0.5 天 |
| **S-7** | 部署侧是否关掉反代缓冲未验证 | 反代会攒够 buffer 才往下发，流式直接变「更慢的下载」 | Nginx：`proxy_buffering off`、`proxy_cache off`、`X-Accel-Buffering: no`；HTTP/2 已确认可用（`/raw` Range 返回 `HTTP/2 206`） | 0.5 天 |
| **S-8** | 限流未做（合规项 WEB-08 也还挂着） | PCM 端点比 raw 贵约 100×，必须限流后再上线 | 令牌桶（per IP + 全局），与 WEB-08 一起做 | 1 天 |
| **S-9** | 无流式观测 | 出问题只能靠用户反馈 | 指标：TTFB、首块耗时、chunk 间隔、under-run、并发数、CPU；沿用 `decodeHits` 的计数风格 | 1 天 |

### A.4.2 SDK（OrzAudioCore）

| ID | 现状 | 结论 / 方案 | 估算 |
|:--|:--|:--|:--|
| **K-1** | ABI 1.1 只有 `orz_decoder_create_memory` 与 `create_file_v1`（mmap），没有 read-callback | **不做 ABI 1.2 的 read-callback**：后端都要求完整输入（§1），加了也省不掉什么，只会增加 ABI 面积 | 0（决策） |
| **K-2** | 服务端渲染能力已足够：`orz_decoder_render_f32` 可增量、`orz_decoder_cancel` 可中断、`orz_decoder_seek` 可定位 | 无需改 SDK | 0 |
| **K-3** | 客户端 ring 只有「从 decoder 拉」一种形态（`PCMStream` / `PcmStream` / worker+worklet） | 新增 **`PCMRelayStream`**：外部线程往 ring 里 push 网络块，sink 侧契约不变。放进 SDK 才能三端一致（否则三份重复实现，正是「下沉边界」要避免的） | 3–5 天（含三端测试） |
| **K-4** | 服务端用 `create_memory`（整段读入 RAM） | 可改 `create_file_v1`（mmap），省一次拷贝；大文件更明显 | 0.5 天 |

### A.4.3 客户端

| ID | 现状 | 影响 | 方案 | 估算 |
|:--|:--|:--|:--|:--|
| **C-1** | 三种路由只有 `directFile / wasmDecode / serverDecode`，全部「先拿到完整输入」 | 流式没有落点 | 新增 `PlaybackRoute.remotePCM`：URL → 流式读 → ring → sink。三端都要加，状态机把 `BUFFERING` 拆成「连流中 / 等首块 / under-run」 | 2 天/端 |
| **C-2** | 无断线重连 | 移动网络必然掉流 | 断流 → 用当前播放位置 `?start_ms=` 重连（指数退避，最多 3 次）；失败降级 `/raw` | 1 天/端 |
| **C-3** | seek 能力来自本地 manifest（`ORZ_CAP_SEEK`） | 流式下本地没解码器，manifest 不准 | 能力位改由服务端下发（S-5 的 `X-Orz-Caps`），客户端只信服务端 | 0.5 天/端 |
| **C-4** | subsong 目录来自本地 open | 流式下拿不到 | 改读 S-5 的元数据 | 0.5 天/端 |
| **C-5** | raw 文件缓存（`raw/<sha256>/<fingerprint>.<format>`） | 流式不需要缓存 PCM | 保留 raw 缓存（离线/降级用），PCM 只走内存 ring；**不落盘** | 0 |
| **C-6** | 无网络类型策略 | 蜂窝下一首 1.4GB/h 是事故 | 默认 Wi-Fi/有线启用 PCM 流；蜂窝走 `?start_ms` 重连 + 直接 `/raw`（或提供开关） | 0.5 天/端 |
| **C-7** | Web 用 `fetch().arrayBuffer()` 整段取（`Resources/Public/audio/player.js:556`、`:634`） | 浏览器同样整段等 | 改 `response.body.getReader()` → SAB ring → worklet；`Cross-Origin-Resource-Policy: same-origin` 同源无碍 | 2 天 |
| **C-8** | 队列/播放列表逻辑与传输无关 | 无影响 | 不改 | 0 |

### A.4.4 测试与门禁

| ID | 内容 | 估算 |
|:--|:--|:--|
| **T-1** | `clients/apple/scripts/stub-api.py` 扩展成可配置「慢速 chunk / 中途 500 / 截断 body」的错误注入后端 | 1 天 |
| **T-2** | 断言指标：TTFB、首块延迟、under-run 次数、重连成功率；沿用 `OrzStressSwitch` / `OrzPerf` 的日志口径 | 1 天 |
| **T-3** | 三端一致性：同一曲 TTFB 差异 < 2×；同一 `?start_ms=` 三端位置误差 < 100ms | 0.5 天 |

### A.4.5 待定决策

| ID | 内容 | 阻塞谁 |
|:--|:--|:--|
| **A-1** | 传输格式：裸 PCM（局域网优先）还是 Opus/AAC 编码流（公网优先） | S-1、C-1 的实现形状 |
| **A-2** | 是否允许服务端解码路径进入 App Store 版本（目前只影响延迟，不影响审核） | C-1 的发布开关 |
| **A-3** | 大文件（>1MB 的 xm/it/v2m）是否单独走流式，小文件继续整段下载 | 灰度策略 |

## A.5 落地顺序（若启用）

| 阶段 | 内容 | 目标 | 说明 |
|:--|:--|:--|:--|
| **Q0（已做）** | 预热 raw + single-flight 下载 + 预热深度 2 | Apple median 36ms / Android TV 356ms | 见 `../performance.md` |
| **Q1（唯一仍值得做的）** | **解码器预热**（next-handle pre-open）+ API 连接预热 | Android TV median → <150ms | 不碰协议、不碰服务端 |
| **Q2（仅大文件时考虑）** | S-1/S-4/S-5 + C-7（只对 >1MB 的 xm/it/v2m 走流式） | 5MB 文件首块 < 500ms | 影响 2.2% 曲目；要先证明预热不够 |
| **Q3（不做）** | 全面流式 / 编码流 | — | 按 0.3 已否决 |

## A.6 风险

1. **收益可能不如预期**：P0 的预热解码器若能把 median 压到 150ms 内，真流式的边际收益
   就只剩「大文件」和「首播带宽」。先把 P0 做完再决定 P1 是否值得（这也是本文档
   先写「未动工」的原因）。
2. **服务端 CPU**：一个 4863 首的库，热门曲目并发解码会打满 CPU；必须 S-2 + S-8 同时上。
3. **两端语义漂移**：流式路径下 seek/subsong/能力位都改由服务端决定，客户端不能再
   用本地 manifest 兜底，否则会出现「三端表现不一致」的老问题（参见 `../responsive.md`
   与 `../row-states.md` 的教训）。
4. **合规**：PCM 端点属于「服务端解码」，若将来用于 App Store 版本需要重新过
   `Docs/compliance/apple.md` 的 APP-04（版权/转码）判定。

## A.7 最小验证（spike，半天）

不动 main、不进发布：

1. 在 `/api/songs/:id/pcm` 上写一个 20 行原型：`Response(stream:)` + 2048 帧/块。
2. `curl -N` 看首块到达时间（对比 `/raw` 整段下载时间）。
3. 用 5.4MB 的 xm 与 35KB 的 xm 各测一次，确认「起播与文件大小解耦」是否成立。

如果 spike 显示首块 delay ≈ 服务端 open 时间（sc68 可能 200–600ms），那么 A-1 的
结论会倾向「编码流 + 平台播放器」，因为裸 PCM 帮不上 open 这一块。
