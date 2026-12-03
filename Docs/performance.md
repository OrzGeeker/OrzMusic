# 性能测量

本文定义 OrzMusic 首屏、API 和播放 HTTP 链路的稳定测量入口。历史模型分工、实施过程和验收记录见已归档的 [全链路性能优化计划](archived/performance-optimization-plan.md)。

## 快速开始

服务启动后运行：

```bash
SERVICE_URL=http://127.0.0.1:8080 \
PERF_REPEATS=3 \
PERF_CACHE_MODE=warm \
./script/performance-smoke.sh
```

默认结果写入 `/tmp/orzmusic-performance-<UTC timestamp>/`：

- `requests.jsonl`：每个请求的原始 curl timing。
- `summary.json`：机器可读的全部样本和分组中位数。
- `summary.md`：便于审阅的中位数表格。

脚本失败时返回非零状态。某个请求失败不会阻止其余样本采集。

## 环境变量

| 变量 | 默认值 | 说明 |
|:-----|:-------|:-----|
| `SERVICE_URL` | `http://localhost:8080` | 待测服务根 URL |
| `PERF_REPEATS` | `3` | 每个请求重复次数，必须为正整数 |
| `PERF_TIMEOUT` | `30` | 单个请求超时秒数 |
| `PERF_CACHE_MODE` | `unspecified` | 建议填 `cold` 或 `warm`，只作结果标签 |
| `PERF_OUTPUT_DIR` | `/tmp/orzmusic-performance-...` | 输出目录 |
| `PERF_RANGE` | `bytes=0-0` | 媒体首字节采样 Range；可按需扩大 |
| `DIRECT_SONG_ID` | 空 | `directFile` 固定样本 ID |
| `WASM_SONG_ID` | 空 | 使用完整 WASM profile 的样本 ID |
| `BUILTIN_WASM_SONG_ID` | 空 | BP/MID/YM builtin WASM 样本 ID |
| `SERVER_SONG_ID` | 空 | `serverDecode` 固定样本 ID |

未提供歌曲 ID 时，脚本仍采集首页和三个初始化 API，并明确省略相应媒体项。

## 样本选择

每次对比必须使用相同歌曲，并记录：

- 歌曲 ID、格式、播放策略、文件大小和时长。
- 应用版本和 commit。
- 服务设备、浏览器版本、网络位置和曲库总量。
- serverDecode 缓存是否存在。

不要根据标题猜测播放策略，以 `/api/songs` 返回的 `playStrategy` 为准。WAV 需要额外确认文件头，因为 PCM WAV 可以由服务端优化为 `directFile`。

## 冷缓存与热缓存

`PERF_CACHE_MODE` 只标记结果，不会替用户清理浏览器、代理、系统页缓存或 WAV 文件。

- 首屏冷缓存：使用新的浏览器 profile 或禁用缓存后采集。
- 首屏热缓存：正常刷新并保留浏览器/代理缓存。
- serverDecode 冷缓存：只在明确确认目标 cache key 后按运维流程处理；不要删除整个 CAS 或 volume。
- serverDecode 热缓存：先成功播放/预热同一首歌，再运行脚本。

HTTP Range 采样可测媒体端点的 TTFB 和部分传输，但不能替代浏览器真实的点击到首帧指标。WASM 下载、编译、Worker ready、underruns 和实际首帧由后续 `PERF-018` 统一采集。

## 历史时长回填

歌曲列表与搜索请求不会再顺带探测或写入缺失时长。需要修复历史数据时，在连接目标 PostgreSQL、且 `CAS_ROOT` 指向同一份音频存储的环境中显式运行：

```bash
# 先预览候选数量，不读取音频、不写数据库
make backfill-durations DRY_RUN=1

# 小批量验证；确认结果后再逐步扩大 LIMIT
make backfill-durations LIMIT=100 BATCH_SIZE=25 CONCURRENCY=2
```

命令读取与 Web 服务相同的 `DATABASE_HOST`、`DATABASE_PORT`、`DATABASE_USERNAME`、`DATABASE_PASSWORD`、`DATABASE_NAME` 和 `CAS_ROOT`。默认批次为 50、探测并发为 2；底层探测优先使用 OrzAudioCore，必要时回退到带 5 秒超时的 `ffprobe`。

每个 CAS 缺失、探测失败或超时的条目都会输出歌曲 ID、格式和原因，并保留 `duration = NULL`。因此命令可以中断后重跑；已经成功写入的歌曲会被自动排除。该维护命令不会随 Web 服务启动自动执行。

## PostgreSQL 搜索索引部署

`CreateSearchTrigramIndexes` migration 会执行 `CREATE EXTENSION IF NOT EXISTS pg_trgm`，部署数据库账号必须具备在目标数据库安装该扩展的权限。迁移随后为 `lower(songs.title)` 和 `lower(artists.name)` 创建 GIN trigram 索引，并为歌曲的 `artist_id` 建立 B-tree 连接索引。

回滚会删除这三个索引，但会保留 `pg_trgm` 扩展，因为同一数据库中的其他对象可能也依赖它。生产升级前应在备份后运行 migration；权限不足时 migration 会失败并保持未应用状态，需要由数据库管理员先安装 `pg_trgm`，再重试 migration。

## 静态资源交付

应用层启用 Vapor 的可压缩响应压缩，并按 URL 类型设置缓存策略：

- HTML 使用 `no-cache`，API 使用 `no-store`。
- 带 `v=` 内容版本的 JS/CSS/JSON/SVG/WASM 和固定版本 vendor 路径使用一年 `immutable`。
- 其他静态文本资源使用一小时并要求重新验证。
- 音频不动态压缩，Range、ETag、Last-Modified 和跨源隔离响应头保持不变。

本机真实曲库复测中，首屏关键资源从 identity 的 155,819 bytes 降至 gzip 的 46,940 bytes，传输体积减少 69.9%。XM 浏览器实播显示 WASM 实时解码且进度正常推进。该结果覆盖 `make run` 的 HTTP 应用入口；部署到 HTTPS 反向代理后仍需运行 `script/release-smoke.sh`，并在浏览器复验跨源隔离与 WASM 播放，确认代理没有覆盖响应头或再次压缩音频。

## 服务端解码并发

`SERVER_DECODE_CONCURRENCY` 控制不同冷缓存 key 的全局并行解码数，默认 1，配置范围为 1～32。相同 key 会先由 single-flight 合并，所以所有等待者只占一个解码槽；有效 WAV 热缓存会在进入 coordinator 前返回，不占 permit。

每次服务端解码输出 `server_decode` 结构化日志，字段包括 `cache_hit`、`format`、`queue_ms`、`decode_ms` 和 `output_bytes`。失败日志为 `server_decode_failed`，额外包含 `reason`，但不会记录完整源文件路径。单机应先保持默认值，用实际 CPU、内存和磁盘指标验证后再提高：

```bash
SERVER_DECODE_CONCURRENCY=1 make run
```

## 生产日志与数据库连接池

Compose 的生产默认日志级别为 `info`。这会保留启动、请求、迁移和
`server_decode` 等运维日志，同时抑制 debug 级 SQL 等高频诊断输出。临时排障可显式
设置 `LOG_LEVEL=debug`，完成后应恢复 `info`。

FluentPostgresDriver 当前默认每个 EventLoop 最多建立 1 条连接，请求等待连接的上限为
10 秒。不要把“每个 EventLoop”误认为整个进程只有一条连接；本机 8 个 EventLoop
实际稳定持有 8 条空闲连接。生产变更前可用以下只读查询核对 PostgreSQL 上限与连接状态：

```sql
SHOW max_connections;
SELECT state, count(*)
FROM pg_stat_activity
WHERE datname = current_database()
GROUP BY state
ORDER BY state;
```

2026-07-26 的真实本机基线为 PostgreSQL `max_connections=100`、应用空闲连接 8 条。
对 `/api/songs?limit=20` 执行 200 次、并发 32 的请求，平均 53.5ms、P50 40.2ms、
P95 137.5ms、最大 165.1ms，全部成功且未触发 10 秒连接等待。基于该结果没有覆盖
驱动默认 pool 参数；只有出现连接等待证据，或应用连接总数逼近 PostgreSQL 上限时才调参。

### 低峰期预热

预热命令必须显式限定范围，不提供选择器时会拒绝运行；不会在 Web 服务启动时自动扫描曲库。建议先 dry-run：

```bash
# 单曲或明确 ID 列表
make warm-decode-cache SONG_ID=<uuid> DRY_RUN=1
make warm-decode-cache SONG_IDS=<uuid1,uuid2> CONCURRENCY=1

# 按格式，或只取该格式最近导入的 N 首
make warm-decode-cache FORMAT=sc68 DRY_RUN=1
make warm-decode-cache FORMAT=sc68 RECENT=10 CONCURRENCY=1
```

选择器组合时取交集。命令只处理实际解析为 `serverDecode` 的曲目，跳过 direct/WASM；已有有效 PCM WAV 计为 `cache_hits` 并跳过解码。汇总包含选择数、可预热数、新生成数、cache hit、跳过数、缺失文件和失败明细；任一失败返回退出码 2。

### 按命中收敛预热范围

`serverDecode` 每次命中都会记一笔（`ServerDecodeHitTracker`，落盘在
`data/decode-hits.json`，可用 `DECODE_HIT_STATS_PATH` 覆盖）。先看哪些格式还有人要服务端转码：

> `docker-compose*.yml` 已经把宿主 `./data` 绑到容器的 `/app/data`
> （`DECODE_HIT_STATS_DIR` 可改），所以命中统计活得比容器久，宿主上的 CLI 也能直接读。
> 容器里不挂这个卷的话，每次重建都会把 14 天窗口清零。

```bash
make decode-hits
# decode-hits path=data/decode-hits.json formats=1
# decode-hits format=sc68 count=42 last=2026-11-20T10:12:03Z
```

然后只预热「最近 14 天至少被请求过 1 次」的格式：

```bash
make warm-decode-cache RECENT=50 MIN_HITS=1 HITS_WINDOW_DAYS=14
# 汇总里多一项 skipped_no_recent_hits=<被跳过的曲目数>
```

客户端能本地解码的格式（Android `android-full` profile 覆盖 23 个）本来就不会再走
`serverDecode`，命中统计会把它们自然淘汰掉——不需要手工维护格式白名单。


### 容量报告与安全清理

缓存治理命令默认只报告，不删除。清理策略也默认 dry-run，必须额外提供 `APPLY=1` 才会修改文件：

```bash
# 文件数、总字节及各 SDK fingerprint 占用
make maintain-decode-cache

# 预览旧 fingerprint 清理
make maintain-decode-cache REMOVE_OLD_FINGERPRINTS=1

# 预览将缓存收敛到 4 GiB；确认后显式执行
make maintain-decode-cache MAX_BYTES=4294967296
make maintain-decode-cache MAX_BYTES=4294967296 APPLY=1
```

删除只扫描 `CAS_ROOT/.cache/wav` 的直属 WAV 文件，拒绝符号链接路径逃逸，不递归进入其他目录。默认保护最近 300 秒生成的文件；Web 流式响应在整个发送期间持有跨进程共享文件锁，清理只有取得排他锁后才能删除，因此不会删除正在播放的缓存。未知命名文件只报告为 `unrecognized`，不参与自动选择。

## 浏览器首帧诊断

诊断默认关闭；关闭时页面不会设置上报回调，也不会请求诊断 endpoint。需要短期采样时显式启动：

```bash
PLAYBACK_DIAGNOSTICS_ENABLED=true make run
```

每次成功首帧只上报一条 `playback_first_frame`：策略、格式、资源 fetch、WASM ready、Worker ready、first frame、点击到 playing、underruns 快照及是否 fallback。三种策略使用同一字段集合，不适用的阶段为 `null`。payload 不包含歌曲 ID、标题、URL/路径或用户标识；后端限制格式字符及所有数值范围，并只写结构化应用日志，不连接第三方分析服务。采样结束后移除环境变量并重启服务。

### WASM Worker 预热与复用

页面不会在首屏无条件下载 WASM。只有用户 hover、键盘聚焦或选择一首 `wasmDecode` 曲目后，才通过空闲回调预热对应 bundle：

- `bp`、`mid`、`ym` 使用 builtin bundle。
- 其他 WASM 格式使用 full bundle。

每个 bundle 最多保留一个空闲 Worker。切歌时旧 generation 先 cancel、destroy decoder 并回报 stopped，之后 Worker 才能回池；自然结束也会销毁 decoder 后回池。预热或运行失败的 Worker 会被终止，下一次交互可重新创建。该复用不跨 builtin/full bundle，也不复用 decoder handle。

## 基线报告规则

- 冷、热各运行至少三次，比较中位数。
- 保留原始 JSONL，不只复制摘要。
- 优化前后使用相同设备、服务版本之外的相同数据集和样本。
- 报告失败、超时和回退，不从中位数中静默删除异常请求。
- 首轮只记录趋势；性能预算在 `PERF-002` 根据真实部署基线确定。

## 2026-07-26 优化收口结果

环境为同一台 Apple Silicon MacBook Air、`make run` 的 Swift debug 服务、
PostgreSQL/CAS 本机连接、5,533 首相同曲库。固定 HTTP 样本为 MP3/direct、
MOD/full WASM 和 WAV/server。每组各三次，下表为中位数：

| 链路 | PERF-002 基线 | 收口 cold 标签 | 收口 warm 标签 | 结论 |
|:-----|--------------:|---------------:|---------------:|:-----|
| 首页 | 32.140ms | 5.261ms | 4.801ms | 改善 |
| songs API | 420.362ms | 12.357ms | 16.310ms | 显著改善 |
| formats API | 7,325.537ms | 6.981ms | 6.128ms | 显著改善 |
| playlists API | 199.195ms | 3.126ms | 2.602ms | 显著改善 |
| direct HTTP 首字节 | 149.643ms | 3.626ms | 5.114ms | 改善 |
| WASM 源文件首字节 | 57.013ms | 3.731ms | 3.584ms | 改善 |
| server warm 首字节 | 129.676ms | 4.875ms | 4.299ms | 改善 |

这里的 `cold`/`warm` 是采集标签；curl 每次直达源站，脚本不会删除浏览器缓存或
serverDecode WAV。为避免误导，不能把 4.875ms 解释为 server cold：PERF-002 的同机
自然冷样本仍是前两次 30 秒超时，说明“整曲解码后响应”本身没有改善。实施结果是通过
single-flight、全局并发 1、显式预热和容量治理让生产请求尽量命中约 4.3ms 的热缓存，
而不是把冷解码伪装成流式响应。

浏览器诊断的真实样本为：MP3/direct 点击到首帧 67.20ms、XM/WASM 72.73ms
（资源 fetch 9.94ms、Worker ready 67.37ms）、热 SC68/server 15.74ms。它们验证三条
播放链路和诊断字段，但各只有一次，不作为“三次中位数”宣称。WASM Worker 后续增加了
按交互预热和同 bundle 复用；第二首同 profile 不重复加载模块。

未改善或尚未覆盖的边界：

- server cold 仍需完整解码；当前选择预热，不实施复杂的流式转码。
- ABI v1 不支持增量输入，WASM 仍需完整下载源文件后创建 decoder。
- 本轮只覆盖本机 HTTP 应用入口；HTTPS 反向代理、真实远端网络和 ARM64 生产主机仍需
  按部署 smoke 复验，不能由本机结果替代。
- 首帧诊断默认关闭；没有建立持续遥测或第三方监控。

---

## 快速切歌压测与首播延迟基线（2026-12-03）

起因：真机反馈「OGG 播放中快速切换音乐必崩」。压测脚本遍历 23 个格式各取一首，
每首只播 250ms 就切走，制造「上一个流没拆完、下一个已经开始」的重叠。

### 崩溃根因（Apple）

`NativePCMPlayer.handleSpectrumTap` 把 `AVAudioPCMBuffer.floatChannelData` 的指针
带进了异步队列；buffer 内存只在 tap 回调期间有效，切歌后立刻复用 → use-after-free
（`SIGSEGV` + pointer authentication failure）。修复：**在回调线程内**把样本拷成
自己拥有的数组，FFT 仍在串行队列里跑。顺带把 AVPlayer 侧 `MTAudioProcessingTap`
的 `clientInfo` 从 `passUnretained` 改成 `passRetained` + `finalize` 释放。

### 延迟统计（首播 = `play()` 到 `isPlaying`）

| 平台 / 场景 | min | median | max | avg |
|---|---|---|---|---|
| Apple 模拟器，66 次切换，修复后 | 29ms | 51ms | 756ms | 71ms |
| Apple 模拟器，修复前（对照） | 29ms | 43ms | 1060ms | 85ms |
| Android TV（TCL，API 30），66 次切换 | 180ms | 361ms | 1055ms | 386ms |

读法：

- **Apple 中位数 ~50ms**，长尾来自「某个格式第一次播放」——要先把整个 raw 下载下来
  （`NativePlayback.download` 用 `URLSession.data` 一次性取完）。
- **Android 中位 ~360ms**，比 Apple 高一个量级：`startNative` 同样是「先下完整个 raw
  再开流」，而 TV 的解码线程 + AudioTrack 启动还有固定开销。
- 两个平台都加了**预热下一首**（`prewarmNextTrack` / `prewarmNextTrack()`），
  但在 250ms 的压测节奏下收益不明显（预热本身还没下完就该切了）；正常听歌
  （每首 1~3 分钟）时下一首基本已经落盘。

### 「边下边解」为什么不是答案（2026-12-03 实测）

先把首播延迟拆开量了一遍（Android TV，`OrzPerf` 日志，2 轮 × 44 次切换）：

| 阶段 | 典型值 | 说明 |
|---|---|---|
| `rawFor` 命中缓存 | 1ms | 预热生效时就是这个 |
| `rawFor` 未命中 | 25–80ms，冷启动 196–507ms | 首次 TLS/首字节最贵 |
| 解码器 open | 1–41ms，**sc68 618ms / xm 121ms** | CPU 密集，与网络无关 |
| open → 第一块 PCM | 3–25ms | 建流 + AudioTrack 启动 |

结论：**所有解码器都要完整输入才能 open**（libopenmpt / gme / sidplayfp 都是先把
整个文件读进内存解析），所以「边下边解」省不掉 open，也省不掉「等最后一个字节」——
它最多把 `rawFor` 里那段拷贝去掉，收益在 10ms 量级。真正的固定成本是
**解码器 open**（TV 上 sc68 618ms、xm 121ms）和**冷启动网络**。

所以这一轮改的是数据支持的三件事：

| 改动 | 效果 |
|---|---|
| **下载 single-flight**（`RawDownloadCoordinator` / `SingleFlight`） | 预热和 play 会同时要同一首，之前各发一次请求：实测同一首 `it` 被下两次、各 ~500ms。合并后 22 个格式 22 次下载、无重复 |
| **预热深度 1 → 2** | 模块文件几十 KB，多拉一首的代价远小于切歌等待 |
| **Apple 子歌目录缓存**（`SubsongCatalog`） | 读子歌要**另开一个解码器**，同一首反复切会重复付这个钱；按「路径+大小+mtime」缓存后省掉一次 open |

实测（同参数、同生产服务端）：

| 平台 / 指标 | 优化前 | 优化后 |
|---|---|---|
| Apple 模拟器 median / avg | 51ms / 71ms | **36ms / 65ms** |
| Android TV median / avg | 373ms / 478ms | **356ms / 414ms** |
| Android 重复下载 | `it` 2 次 × ~500ms | **0**（22 格式 22 次） |

Android 的中位没怎么动，符合上面的分析：它的瓶颈是 **sc68 open 618ms** 和
「必须先整段下载」，不是下载重复。

### 解码器预热（next-handle pre-open，2026-12-03）

既然 open 是固定成本，就把「下一首的 open」提前到预热里做：

| 端 | 做法 |
|:--|:--|
| Apple | `PCMStreamWarmup`：预热时直接 `PCMStream.open(contentsOfFile:)`（open + ring 分配），播放时 `take()` 接管，`start()` 仍由播放器调用 |
| Android | `WarmDecoders` + `core/util/WarmHandles`：预热时 `createDecoder`，`NativePcmPlayback` 在后台准备线程 `take()` 接管 |

实现里踩到并修掉的两个坑（都写进了单测）：

1. **`take` 撞上「还在 open」不能返回 null** —— 调用方会再 open 一次，实测 TV 上
   356ms → **394ms**，比不预热更慢。现在 `take` 会等进行中的 open（上限 500ms）。
2. **预热的是「下一首」，而 `take` 可能是「当前这首」** —— 单槽会在这一刻把下一首的
   预热扔掉，导致永远预热不中。现在按 key 存（容量 2），`take` 只取匹配项。

实测（同参数、同生产服务端）：

| 平台 / 指标 | 预热前 | 预热后 |
|:--|--:|--:|
| Apple 模拟器 median / avg | 36ms / 65ms | **34ms / 56ms** |
| Android TV median / avg（3 轮 66 次） | 356ms / 386ms | **327ms / 355ms** |

预热后的阶段拆解（Android TV，44 次切换）：`rawFor` miss 中位 40ms、
`prepare total` 中位 38ms、`firstPcm` 中位 6ms —— 加起来只有 ~84ms，但端到端
中位是 327ms。

**所以 Android 剩下的 ~240ms 不在解码，而在 Media3/MediaSession 的命令管线**
（`stop → clearMediaItems → setMediaItem → prepare → playWhenReady` 每一步都要过
`MediaController` 的跨进程命令队列，状态再回推）。

### Media3 命令管线优化（2026-12-03）

播放服务和 UI 在同一个进程，所以切歌可以直接调播放器对象，不必过
`MediaController` 的五条异步命令。做了两件事：

1. **同进程直连**（`PlaybackBridge`）：`stop` / 切歌直接调 `OrzPlaybackPlayer`；
   `MediaSession` 仍然挂在同一个 `Player` 上（它只是监听者），通知栏/锁屏行为不变
   （`dumpsys media_session` 的 metadata 可验证）。其它命令继续走 `MediaController`。
2. **引擎收尾异步化**（`NativePcmPlayback.releaseAsync`）：`release()` 里的
   `join` + `AudioTrack.release()` 在 TV 上实测 **136ms**，而且它卡在下一首的起播路径上。
   现在主线程只做「标记停止」，join/close 交给专用收尾线程（`orz-native-reaper`）。

实测（TCL TV，生产服务端）：

| 场景 | 优化前 median / avg | 优化后 median / avg |
|:--|--:|--:|
| 快速连切（250ms 间隔，3 轮 66 次） | 327ms / 355ms | **221ms / 284ms** |
| 单次点击（2s 间隔，22 次） | 297ms / 345ms | 304ms / 587ms※ |

※ 单次点击这一组**没有变快**，说明 MediaController 不是它的瓶颈 ——
用 `-e direct_player 0` 做了同参数 A/B，两条路都是 ~300ms。

### 单次点击剩下的 ~300ms 在哪（下一步）

打点（`SwitchTrace`，日志 tag `OrzPerf`）显示：

```
startSong=0  stop-direct=15   coroutine-start=17
rawFor-io-done=19      ← IO 侧 19ms 就干完了
raw-ready=223          ← 回到主线程花了 200ms
switchTo=225  decoder-ready=248  sink-ready=288  native-ready≈400  isPlaying≈420
```

`rawFor` 在 IO 线程 19ms 完成，但协程**回到主线程**等了 200ms；`native-ready` 的
`handler.post` 同样排队 100–200ms。即主线程被占满，而不是播放器慢。
最可疑的是**声场波形每帧刷新 + 全量 state 更新引起的重组**（TV 的 GPU/CPU 都很弱）。

#### 这 ~200ms 到底是不是 UI 造成的：直接量

用 `MainLagProbe`（`-e main_lag 1`，后台线程每 250ms 往主线程 post 一个空任务，
量它多久被执行）+ 一个 A/B 实验：

| 场景 | 主线程排队延迟（median / p90） | 切歌延迟（median / avg） |
|:--|--:|--:|
| 播放中、6 秒才切一次（声场在跑） | **10ms / 71ms** | — |
| 快速连切（1.2 秒切一次） | 43ms / 153ms | 285ms / 330ms |
| **UI 停掉（按 HOME）后连切** | 无 UI 线程工作 | **137ms / 160ms** |

三个结论：

1. **声场不是瓶颈**：播放中主线程排队中位只有 10ms。所以「声场限帧」收益很小，
   不做。
2. **切歌时的重组是真的贵**：UI 可见 ~285ms vs UI 不可见 ~137ms，**~150ms 是 UI 造成的**，
   而且只在「切歌那一刻」出现（连续动画不背这个锅）。
3. 不需要 `Choreographer` 再确认——上面的 A/B 已经能定量。

所以「减少切歌重组」这条**有约 150ms 的收益**（占当前 300ms 的一半），但它是 UI
重构，得先定位到具体是哪个 composable（列表行 / 播放坞 / 正在播放页），
不能盲改。停在这里，等单独一轮做 profiling + 定向优化。

### 真流式（服务端增量 PCM）的完整阻塞项

「边下边解」在客户端走不通（所有后端 open 都要完整输入），真流式只能是
「服务端解码 → 增量 PCM → 客户端边收边播」。

**2026-12-03 评估结论：不做全面流式。** 生产曲库 p50 只有 40KB、74% 的曲目 < 100KB，
流式能省的只有「下载」这一段（25–80ms），却要多付 RTT 与服务端 CPU，净收益 ≈0；
只有 2.2% 的大文件（>1MB，主要是 xm/it/v2m）真受益，而它们用预热就能覆盖。
服务端解码保留为「本机播不了」的兜底。详见
[`backlog/streaming-roadmap.md`](backlog/streaming-roadmap.md)（含数据、`W-1` 偏离项、
以及只对大文件启用时的阻塞项清单）。

### 还能做的优化（按性价比）

1. **预热解码器（next-handle pre-open）**：open 才是真正的固定成本。
   把下一首的 decoder **提前打开**并在切歌时移交，可省掉 121ms（xm）～618ms（sc68）。
   代价是同一时刻多持有一个句柄（内存 + 需要 LRU 与销毁时机）。
2. **服务端 PCM 流**：模块格式由服务端按 Range 返回 PCM，客户端零下载起步；
   代价是带宽与缓存策略要重算。
3. **冷启动网络**：TV 上首个请求 196–507ms 是 TLS/首字节，可在启动时对 API 做
   一次预热连接（`ConnectionPool` 保活 + 预连接）。
4. **压测门禁扩成"顺序播放 2 秒"模式**，才能量化预热深度 2 的收益（250ms 的
   快速切换节奏跑不到预热完）。
