# OrzAudioCore 后续任务清单

> 最后更新：2026-12-30（P2-7 完成：vendored asap 升到 8.0.1，OrzAudioCore 1.6.1 发布并锁定）

这份清单记录 OrzAudioCore 下沉计划中尚未完成、但不阻塞 OrzMusic 当前功能的工作。任务按可独立推进的粒度拆分，默认适合交给 5.5 轻度模型逐项处理。

## 当前基线

- OrzMusic 已消费外置 OrzAudioCore SDK v1.6.1（含 Android 产物）。
- 内嵌 decoder 源码与旧构建脚本已从 OrzMusic 移除。
- C ABI v1、Swift 封装、Web/WASM 封装、manifest、full/lite WASM、缓存 fingerprint 和基础 CI 已落地。
- OrzMusic 当前播放功能不依赖以下剩余任务；这些任务主要提升 SDK 独立发布质量、平台覆盖、安全和可观测性。
- 2026-11-30：Apple 客户端（`clients/apple`）迁入本仓库后做了三端（Apple / Android / Web+服务端）对照，新增 `P0` 下沉任务与 `§下沉边界`。
  其中 P0 是**三端行为已经不一致**造成的功能/一致性缺口，不再是「不阻塞当前功能」——Apple 端的 seek 与 subsong 缺失就来自这里。

## 执行原则

- 每次只领取一个任务，避免把验证范围扩大到不可控。
- 优先在 OrzAudioCore 独立仓库完成 SDK 侧工作，再按需更新 OrzMusic 的锁文件、文档或回归测试。
- 不改变 OrzMusic 播放策略，除非任务明确要求消费新的 SDK 能力。
- 涉及 Release artifact、CI、平台矩阵或缓存 fingerprint 的改动，必须同时更新文档和验证命令。
- 若只做调研或 CI 配置，可以不发布 SDK；若修改 decoder 行为或公共 ABI，必须发布新版本并在 OrzMusic 中锁定消费。

## 下沉边界（2026-11-30 三端对照结论）

判据一条线：**依赖解码器行为、且必须跨端逐字节/逐语义一致的东西下沉；依赖产品策略、平台音频设备、网络与 UI 的留在应用层。**

| 下沉目标 | 判据 | 典型内容 |
|:---------|:-----|:---------|
| C ABI（真·OrzAudioCore） | 只有 SDK 拿得到解码器内部状态，或三端语义必须一致 | seek 语义、subsong 元数据、probe 回退、输入装载 |
| SDK 官方绑定层（随 xcframework / AAR / WASM 发布） | 骨架相同、各端可自己写但必然漂移 | ring buffer + 解码泵、诊断计数、热路径缓冲复用 |
| 不下沉 | 产品决策 / 平台设备 / 网络 | 播放策略、队列、HTTP、CAS、音频 sink、UI |

三端重复实现的具体证据（2026-11-30 快照）：

| 能力 | Apple | Android | 服务端 / Web |
|:-----|:------|:--------|:-------------|
| seek 快进兜底 | 未实现，`ORZ_CAP_SEEK` 缺失即禁用进度条（`clients/apple/docs/architecture.md` §7.1） | `NativePcmPlayback.seekByRendering()` 重开句柄渲染丢弃，实测 sc68 跳 90s ≈ 22ms | 服务端生成整曲 WAV，无 seek 语义 |
| 运行时格式清单 | `NativeAudioCore.swift:42-70` 手写 `category → group` switch | `RuntimeDecoderManifest.kt` + 生成的 `DecoderManifest.generated.kt` | `Sources/OrzAudioKit/AudioDecoder.swift:47-61` 同一份枚举映射；Web 另有一份 |
| 流式 ring + 解码泵 | `NativePCMPlayer.swift`（`StreamingRing` + `decodeLoop` + 静音暂停 + 诊断） | `PcmStream.kt`(321 行) + writer 线程；手工抄了 `const val CAP_SEEK = 1 shl 2` | Worker + AudioWorklet ring |
| 输入装载 | `Data(contentsOf:)` 整文件进内存，SDK 再持有一份 | `file.readBytes()` 整文件进内存 | 服务端 `mappedIfSafe`；WASM 必须整块 |
| 错误可恢复口径 | 自定义 `NativeDecodeError` switch | 自定义 `fail()` 文案 | `native 失败回落 /stream` 各写一遍 |

明确**不下沉**：`PlaybackPolicy` / `PlaybackRoute`（`clients/apple/Sources/OrzMusicCore/PlaybackPolicy.swift` 的注释口径正确）、`PlaybackQueue`、`Transport`、DTO、`FormatCatalog` 的呈现层（组标题文案、组内排序、chip 布局）、原始文件下载与缓存生命周期、CAS、`MediaSessionController`、`AVAudioSession` 配置、所有平台音频 sink。

## 优先级 P0

> 2026-12-01：P0-5 已完成（v1.5.0 发布 + OrzMusic 锁定）。
>
> P0 全部属于同一次 `ABI v1.1` minor 发布（P0-5），必须一起锁定消费；拆开单独发布会让 Apple/Android 各卡在一个半成品 ABI 上。
>
> 2026-11-30 进展：P0-1 ~ P0-4 已在 OrzAudioCore 工作区实现并通过本地验证（`ctest` 5 例、
> `swift test` 3 例、23 格式 conformance、builtin-lite 与 full 双 profile 构建）。
> 实现要点与验收记录见 OrzAudioCore `CHANGELOG.md` 1.5.0 与 `Docs/orz-audio-core.md`；
> 剩余工作只有 P0-5（发版 + 三端锁定）。

### P0-1 统一 seek 语义：SDK 内部渲染快进兜底

> 状态（2026-11-30）：**已实现**于 OrzAudioCore `1.5.0` / ABI 1.1 工作区，尚未发布；发布与三端锁定见 P0-5。

- 建议模型：5.5 轻度（需要读 `orz_audio_core.h` 与 decoder adapter 层）。
- 仓库：OrzAudioCore。
- 现状：`ORZ_CAP_SEEK` 缺失的格式（sc68 / sid / gme 系…）客户端只能自己重开句柄渲染丢弃。Android 实现了，Apple 干脆禁用 UI —— 同一格式两端行为不同。
- 目标：`orz_decoder_seek` 在能力缺失时由 SDK 内部快进，客户端只看到一个 seek 语义。
  ABI 文档已声明「句柄拥有创建后仍需使用的输入字节」，所以 SDK 内部有材料重建 decoder，不需要客户端配合。
- 范围：`orz_decoder_seek` 实现 + 新能力位 `ORZ_CAP_SEEK_FAST_FORWARD`（原生 seek 仍是 `ORZ_CAP_SEEK`），manifest 同步；不新增符号。
- 语义要求：
  - 目标超过 `duration_seconds` 时钳到末尾并返回 `ORZ_OK`（与三端现行 clamp 一致）。
  - 快进期间 `orz_decoder_cancel` 必须能打断，并在 10ms 量级返回 `ORZ_ERROR_CANCELLED`。
  - 失败时句柄仍可继续 render（不能把旧状态搞坏）。
- 验收：
  - sc68 跳到 90s < 100ms；conformance 的 PCM 与「重开句柄快进」逐字节一致。
  - 三端删除客户端 seek 分支后行为一致（Apple 恢复进度条，Android 删 `seekByRendering`）。
- 风险：中。第三方 decoder 重建可能泄漏/吞吐抖动，需要用现有 TSan/ASan 任务（P1-3、P3-3）覆盖。

### P0-2 原生文件 / mmap 创建入口

> 状态（2026-11-30）：**已实现**于 OrzAudioCore `1.5.0` / ABI 1.1 工作区，尚未发布；发布与三端锁定见 P0-5。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 现状：唯一入口 `orz_decoder_create_memory` 要求整块输入；Apple `Data(contentsOf:)` + SDK 内部拷贝 = 双份峰值（最大 XM 5.5MB），Android `file.readBytes()` 同理。
- 目标：新增 `orz_decoder_create_file_v1(const char *path, const char *format_hint, const orz_decoder_config *config, OrzDecoderHandle **out_decoder)`，内部 mmap/顺序读。
- 范围：新公共符号 + POSIX/Win32 适配 + manifest/文档；**不碰**已否决的增量输入方案（见 `Docs/wasm-incremental-input-evaluation.md`）。
- 语义要求：失败码与 `create_memory` 一致；WASM 构建返回 `ORZ_ERROR_UNSUPPORTED_OPERATION`。
- 验收：
  - 5.5MB XM 的峰值内存对比报告（before/after）写进 release notes。
  - 三端 smoke 能创建并 render 至少各 1 个格式；ABI 报告（P1-1）包含新符号。
- 风险：低。Windows 路径编码需要单独说明（UTF-8 → wide）。

### P0-3 `stream_info` 报告实际格式 + hint 失败回退 probe

> 状态（2026-11-30）：**已实现**于 OrzAudioCore `1.5.0` / ABI 1.1 工作区，尚未发布；发布与三端锁定见 P0-5。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 现状：`orz_stream_info` 没有 `format_id`，客户端拿不到「实际解的是什么」；四端都把 DTO 的 `fileFormat` 当命令，标签错了就硬失败。`orz_probe(extension_hint, confidence)` 已存在但没人用。
- 目标：hint 语义从「命令」改为「提示」，并把结果写回 `stream_info`。
- 范围：
  - `orz_stream_info` 尾部追加 `format_id`（`struct_size` 判断可用性，保持旧布局兼容）。
  - `create_*` 在 hint 打不开且构建含 `ORZ_CAP_PROBE` 时自动 probe，成功则按真实格式创建。
  - manifest / 头文件注释声明 hint 是 hint。
- 验收：
  - 故意传错 hint 能解码成功，且 `stream_info.format_id` 是真实格式。
  - 旧客户端只填老 `struct_size` 时不崩溃（结构追加兼容性用例）。
- 风险：低到中。避免 probe 在超大输入上做全量扫描。

### P0-4 subsong 元数据查询接口

> 状态（2026-11-30）：**已实现**于 OrzAudioCore `1.5.0` / ABI 1.1 工作区，尚未发布；发布与三端锁定见 P0-5。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 现状：ABI 有 `subsong_count` 与 `orz_decoder_select_subsong_v1`，但没有每个子歌的标题/时长/默认项。Android 只能给序号，**Apple 端完全没有 subsong 能力**（sid/nsf/spc 只播第一首）——这是 SDK 数据缺口造成的平台功能缺口。
- 目标：新增 `orz_get_subsong_info(const OrzDecoderHandle *decoder, uint32_t index, orz_subsong_info *out_info)`，`orz_subsong_info` 含 `title` / `duration_seconds` / `is_default` / `reserved`。
- 范围：新结构 + 新符号 + 各 decoder adapter 填值；无法提供标题的格式返回空串与 `< 0` 时长，不回退成 `BUG`。
- 验收：
  - sid / nsf / spc 至少各 1 个样本返回 > 1 条子歌且带时长。
  - Apple 端能列出子歌列表并切换（P4-5）。
- 风险：中。部分库只在 select 之后才知道时长，需要缓存或二次查询策略，不要求一次到位。

### P0-5 发布 ABI v1.1 并在三端锁定消费

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore（发布）+ OrzMusic（锁文件/文档）。
- 目标：把 P0-1 ~ P0-4 打成一个 minor release（建议 `v1.5.0`），三端制品同步：server native、WASM、apple-full xcframework、Android 产物。
- 范围：release workflow、checksum、`audio-core-sdk.lock.json`、`Docs/orz-audio-core.md`、`Docs/format-support.md`、`THIRD_PARTY_NOTICES`。
- 验收：
  - 三端 conformance 全绿（Apple `scripts/conformance.sh`、Android device test、Web worker 用例）。
  - `make audit-fingerprints` 与 `swift test` 通过。
  - 文档中的 SDK 版本与 lock 文件一致（P4-3 的检查脚本应覆盖）。
- 风险：中。四个制品任一个漏发布都会让某端卡在旧 ABI。
- 状态（2026-12-01）：**1.5.0 已发布并锁定**。OrzMusic 的 `audio-core-sdk.lock.json`、
  Apple `Package.swift`、Android AAR 都已升到 1.5.0；ABI 1.1 的能力位/子歌/统计已在
  三端可用。下一批 SDK 改动（d00 子歌、macOS Intel 通用 slice、Windows ARM64 lite、
  全格式 fuzz 等）已攒在 OrzAudioCore `main` 的 1.6.0，见该仓库
  `Docs/release-1.6.0.md`。

## 优先级 P1

### P1-1 建立 SDK ABI 兼容性报告

> 状态（2026-11-30）：**完成**。`script/abi-report.mjs` 输出 17 个 `ORZ_API`
> 函数 + 6 个公共结构的布局；`abi/abi-baseline.json` 作为基线，CI 用
> `--check` 阻断未声明的 ABI 变化；每个 native 制品的 `metadata/abi-report.json`
> 由 `package-sdk.sh` 一并产出。WASM 只比符号与字段顺序。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：在 CI 中生成公共 `orz_*` 符号和 `orz_audio_core.h` 结构布局报告，作为 release artifact 保存。
- 范围：新增脚本、CI job、README/Release 文档；不修改 ABI。
- 验收：
  - macOS 或 Linux CI 能输出 ABI 报告。
  - 报告只包含公共 `orz_*` 符号。
  - OrzMusic 无需改动，除非文档引用报告位置。
- 风险：低。注意不要把第三方库内部符号误判为公共 ABI。

### P1-2 增加 SDK 消费者示例工程

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：提供最小 C、CMake 和 TypeScript/Web 消费示例，用于验证 SDK 制品能被外部项目独立使用。
- 范围：`examples/`、CI smoke、文档。
- 验收：
  - C 示例能加载本地 SDK artifact，probe 并 render 少量 PCM。
  - Web 示例能加载 npm/WASM 包并完成一次 decode smoke。
  - 示例不依赖 OrzMusic 目录结构。
- 风险：低到中。重点防止示例偷偷引用仓库内部源码。

### P1-3 安全构建：ASan 与 UBSan

> 状态（2026-11-30）：**完成**。新增 `sanitize-asan` / `sanitize-ubsan` 预设；
> CI 的 `sanitizer-lite` 改用 `RelWithDebInfo` + `abort_on_error`/`halt_on_error`，
> 并补跑 ym/mid/bp 的 conformance（本机 macOS 与 CI 同 flags 均通过）。
> 注意 LeakSanitizer 只在 Linux 生效，macOS 需 `ASAN_OPTIONS=detect_leaks=0`。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：为核心 decoder conformance 增加 AddressSanitizer 和 UndefinedBehaviorSanitizer CI。
- 范围：CMake preset、CI job、故障文档。
- 验收：
  - sanitizer job 能跑完核心样本和截断/损坏输入测试。
  - 发现的问题单独修复，不在同一任务里做大范围重构。
- 风险：中。第三方库可能触发已有 UB，需要先分类为可修复、可抑制或上游问题。

### P1-4 manifest 携带分组与标签，提供 JSON 能力接口

> 状态（2026-11-30）：**SDK 侧完成**。`decoder-manifest.json` 每个格式带 `group`，
> 通过 `orz_format_info.group` 暴露；三端绑定已透出。客户端删除手写映射表要等
> SDK 1.5.0 发布并在 `clients/apple` 锁定后做（P4-5 一起）。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 现状：`category → group`（`module/console/synth → modules/retro/synth`）映射在四处手写：Apple `NativeAudioCore.swift:42-70`、服务端 `AudioDecoder.swift:47-61`、Android `RuntimeDecoderManifest.kt`、Web 播放器脚本。新增格式要改四个仓库。
- 目标：让「有哪些格式、怎么分组、显示什么名字」只有 manifest 一个来源。
- 范围：
  - `decoder-manifest.json` 增加 `group` / `label` / 是否 standard 容器；`orz_format_info.category` 保持不动。
  - 新增 `orz_get_format_manifest_json()`（返回与 manifest 一致的 JSON 快照，含 `sdk_version` / `fingerprint`），或由 update 脚本生成各端绑定。
- 验收：
  - 三端格式列表的 id / 数量 / 分组完全一致，且各端手写映射表被删除或被生成物替代。
  - 新增一个格式只需 SDK release，不需要改三个客户端。
- 风险：低。呈现层（组标题文案、组内按曲目数排序、chip 布局）**不下沉**，留在各端。

### P1-5 官方流式封装（ring buffer + 解码泵）

> 状态（2026-11-30）：**Apple 侧完成**。OrzAudioCore 新增 `OrzAudioCoreStream`
> （SwiftPM 产品 + Apple 制品内的 source target）：单解码线程 + 有界 ring、
> 非阻塞 `read(into:frames:)`、入队式 seek/subsong、pause 保留缓冲、诊断计数。
> Android AAR 已有 `PcmStream`，三端规格文档 `Docs/streaming.md` 已落地（解码线程、
> 消费端不阻塞、seek 清空 ring、EOS/pause/close 语义与参数对照表）。
> 剩 `clients/apple` 的 `NativePCMPlayer` 收缩到 sink + 生命周期，等锁定 1.5.0 后做。

- 建议模型：5.5 轻度（建议先做 Apple，Android 复用同一份规格）。
- 仓库：OrzAudioCore（绑定层发布物）。
- 现状：`clients/apple/Sources/OrzMusicNative/NativePCMPlayer.swift` 与 `clients/android/audio-kit/.../PcmStream.kt` 是同一套骨架各写一遍：有界 ring、解码线程、chunk 2048/4096、seek 清空缓冲、暂停/恢复、EOS、控制超时。差异已经开始漂移（Android 手工抄了 `CAP_SEEK = 1 shl 2`）。
- 目标：SDK 发布官方流式封装，客户端只保留平台 sink。
  - Apple：SPM target `OrzAudioCoreStream`（喂 `AVAudioSourceNode` 的 pull 接口）。
  - Android：`PcmStream` 进 AAR（`AudioTrack` sink 留在 app）。
  - Web：Worker 侧 TS module（ring 与 AudioWorklet 边界不变）。
- 范围：绑定层源码 + 规格文档；**音频 sink 与 `AVAudioSession` / `AudioTrack` 配置不进 SDK**。
- 统一规格：默认 2s 缓冲、chunk 大小常量、seek 期间 `read` 返回 0 而不是旧数据、EOS 判定、`underrun` 计数口径、`close()` 的 join 超时。
- 验收：
  - Apple `NativePCMPlayer` 与 Android `NativePcmPlayback` 收缩到只剩 sink + 生命周期，行数显著下降。
  - 两端 `-OrzStressSeek` 类压测输出同一套指标（配合 P1-6）。
- 风险：中。线程模型要写清楚（「同一 handle 串行访问」的约束必须由封装保证），并把 P3-3 多实例测试纳入验收。

### P1-6 解码统计接口（跨端压测可比）

> 状态（2026-11-30）：**完成**。`orz_decoder_get_stats()` + conformance 记录 +
> Swift/Kotlin/TS 绑定；OrzMusic 侧压测脚本可在锁定 1.5.0 后直接引用这些字段。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 现状：Apple `NativePlaybackDiagnostics`（decoded/rendered/underrun/seek/maxBuffered）只在本地看，Android 只有日志，Web 只有长任务指标，三端数字无法横向比较。
- 目标：SDK 提供 decoder 级统计（render 次数、渲染帧数、seek 次数、EOS 次数、输入字节数），sink 级 `underrun` 归 P1-5 的封装。
- 范围：`orz_decoder_get_stats(const OrzDecoderHandle *, orz_decoder_stats *)`；不含时间戳/日志策略。
- 验收：
  - 同一 fixture 在 Apple / Android / 服务端输出的渲染帧数一致。
  - 指标被 P2-1 性能基线报告直接引用。
- 风险：低。

## 优先级 P2

### P2-1 性能基线与回退阈值

> 状态（2026-11-30）：**报告部分完成**。`orz_benchmark` + `script/benchmark.mjs`
> 输出每格式 create/首块/实时倍速/seek 的 JSON+Markdown，首个快照在
> `benchmarks/macos-arm64.md`（SID 24x、AdPlug ~110–130x、sc68 create 73ms 等）。
> CI 只上传报告；回归阈值通过 `--baseline ... --fail-on-regression` 在稳定机器上
> 显式启用，暂不阻断普通开发。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore，必要时同步 OrzMusic 文档。
- 目标：记录每类 decoder 的加载时间、首帧延迟、实时倍速和峰值内存，先报告，后续再设阻断阈值。
- 范围：benchmark 脚本、样本选择说明、CI artifact。
- 验收：
  - 输出 JSON/Markdown 报告。
  - 至少覆盖 `openmpt`、`sid`、`ym`、`v2m`、`sc68`、`adplug`、`bp`。
  - 浏览器/WASM 路径能记录解码倍速或主线程长任务指标。
- 风险：中。不同 CI 机器波动较大，首轮只做趋势记录，不直接阻断 release。

### P2-2 Fuzz 最小语料与入口

> 状态（2026-11-30）：**完成**。`Tests/Fuzz/fuzz_decoder.c` 提供
> `LLVMFuzzerTestOneInput`；默认构建是「同一入口 + 确定性变异 + ASan/UBSan」的
> 可移植驱动（Xcode clang 没有 libFuzzer 运行时），`fuzz-libfuzzer` 预设在 Linux
> 走覆盖率引导。种子直接取 conformance 夹具（ym/mid/bp），不额外提交音乐文件；
> CI `fuzz-smoke` 跑 30s。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：建立 libFuzzer 或 AFL 可用的 `probe/create/render` fuzz 入口和最小 corpus。
- 范围：fuzz target、corpus README、可选 CI 手动任务。
- 验收：
  - 本地可运行短时 fuzz。
  - corpus 包含合法、截断、随机和边界长度输入。
  - fuzz target 不泄漏资源，能覆盖所有公开长度参数。
- 风险：中。不要把大型音乐样本直接提交进仓库。

### P2-3 SBOM 与第三方许可证包

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：Release 中自动包含 SBOM、第三方组件版本和许可证清单。
- 范围：manifest 扩展、生成脚本、release workflow、文档。
- 验收：
  - Release artifact 包含 `THIRD_PARTY_NOTICES` 或等价文件。
  - manifest 中的 decoder 依赖版本与许可证可追溯。
  - OrzMusic 文档能指向 SDK release 的许可证包。
- 风险：低到中。主要是许可证文本归集要准确。

### P2-4 iOS Simulator 消费验证

> 状态（2026-11-30）：**完成**。`script/smoke-apple-simulator.sh` 用 iphonesimulator
> SDK 链接 xcframework 的 simulator slice，并 `simctl spawn` 运行两个可执行文件：
> C ABI 全链路与 `OrzAudioCoreStream` source target。CI `apple-simulator-smoke`
> 日常 PR 在 `macos-26-intel` 上跑、每日全量在 `macos-26`（arm64）上跑（策略与容量证据见 `Docs/ci-runners.md`）；本机 iPhone 18 Pro / iOS 27.2 模拟器已实测通过。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：补齐 iOS simulator 下 Swift Package 或 XCFramework 消费 smoke。
- 范围：CI job、最小 Swift/iOS 测试宿主、文档。
- 验收：
  - CI 能在 iOS simulator 上链接 SDK 并运行最小 decode/probe。
  - 不要求引入 UI，也不要求音频设备播放。
- 风险：中。Xcode 版本和 simulator runtime 容易造成 CI 波动。

### P2-5 WAV 打包与 float→int16 转换下沉

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 现状：服务端 `Sources/OrzAudioKit/CDecoderBridge.swift` 的 `decodeToWAVFile` 与 `WAVFile.swift`(144 行) 手写 RIFF 头、4GB 上限、float→int16 裁剪；Apple / Android 都有各自的 int16 与头部拼接逻辑。
- 目标：提供 `orz_wav_write_header` / `orz_render_wav_file`（或等价的 encoder 小接口），三端不再各写一份 RIFF。
- 范围：新符号 + 头文件文档；不改现有 `render_f32` 输出。
- 验收：
  - 同一 fixture 的 WAV 输出在服务端与 Apple 端 SHA-256 一致。
  - 现有 `serverDecode` 缓存命中率不变。
- 风险：低。但优先级低：Apple 端已不写整曲 WAV（见 `clients/apple/docs/architecture.md` §7.1），先确认真有三端需求再领。

### P2-6 错误可恢复性分类

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 现状：「原生失败是否该回落 `/stream`」各端自己判断（Apple `serverDecode` 回退、`wasmDecode` 不回退；服务端 `CDecoderBridge` 抛错即降 ffmpeg）。`orz_status_message` 只给人看，没有机器可读分类。
- 目标：`orz_status_is_retryable(orz_status)`（或头文件里的语义表），区分「换策略可恢复」（`UNSUPPORTED_FORMAT` / `INTERNAL`）与「输入坏了不建议重试」（`CORRUPT_DATA` / `CANCELLED`）。
- 范围：新符号 + 语义表文档 + conformance 用例；不改错误码值。
- 验收：
  - 三端回落判断改由该分类驱动，不再写自己的 switch。
  - 文档里 `native 失败回落 /stream` 的口径只有一处。
- 风险：低。注意不要把产品策略（是否回落）写进 SDK 语义。

### P2-7 升级 vendored asap 8.0.0 → 8.0.1

> 状态（2026-12-30）：**完成**。OrzAudioCore 发布 `v1.6.1`（commit `cd94de1`），manifest 的
> `sap` decoder 版本由 `embedded` 改为 `8.0.1`，full/server fingerprint 更新为
> `orzaudio-1.6.1-full-459e7e469680` / `orzaudio-1.6.1-server-459e7e469680`；
> OrzMusic 已锁 `audio-core-sdk.lock.json`、Apple `Package.swift`（checksum `15a79412…`）与
> Android AAR 1.6.1，`THIRD_PARTY_NOTICES` 与合规台账同步为 asap 8.0.1。
> 验证：OrzAudioCore release workflow 全绿（含 23 格式 conformance 对比）；sap conformance
> 与 8.0.0 基线逐字段一致（仅 buildInfo/路径不同）；OrzMusic `make check-sdk-docs` 通过。
>
> 2026-12-30 新增。来源：LIC-02 获批回复（`Docs/compliance/license-exceptions/approvals/asap.md`）。
> 上游维护者 Piotr Fusik 明确同意 App Store 例外，同时要求 **"please use ASAP 8.0.1"**
> （我们 vendored 的是 8.0.0；8.0.1 于 2026-11-22 发布，README/COPYING 仍是 GPL-2.0-or-later）。
> 他另外提到考虑日后把 ASAP 也改 MIT（像 RECOIL 那样）；若真发生，下次升级按新许可更新 notices 即可，
> 不再需要例外申请。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore（升 third-party 源码 + 发新 SDK 版本）；OrzMusic（锁新 SDK + 文档版本）。
- 目标：把 vendored asap 从 8.0.0 升到 8.0.1，同时满足上游的版本要求。
- 范围：更新 asap 源码 pin（版本号 / sha256）、重跑 sap conformance、更新
  `THIRD_PARTY_NOTICES` 与文档里的 asap 版本；发布 OrzAudioCore 新版本后升级 OrzMusic 的
  `audio-core-sdk.lock.json` 与各端文档（`make check-sdk-docs` 会检查一致性）。
- 验收：
  - sap fixtures 的 conformance 输出与 8.0.0 无回归（或差异有明确说明）。
  - 三端构建通过；lock file、manifest、`THIRD_PARTY_NOTICES`、compliance 文档里的 asap 版本一致。
  - 若 8.0.1 改了许可（目前看仍是 GPL-2.0-or-later），同步更新许可文案与台账。
- 风险：低。属于补丁版本升级；主要成本是 SDK 发版 + 三端锁定流程。

## 优先级 P3

### P3-1 Android JNI 原型

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：验证 C ABI 能通过 Kotlin/JNI 消费，输出 AAR 原型。
- 范围：Android CMake preset、JNI wrapper、最小 Kotlin API、文档。
- 验收：
  - 至少支持 `probe`、`create`、`streamInfo`、`render`、`destroy`。
  - Java/Kotlin 层使用 `Closeable` 管理 native handle。
  - PCM 输出优先使用 direct buffer，避免每块数据重复拷贝。
- 风险：中到高。该任务是平台扩展，不影响 OrzMusic 当前功能。

### P3-2 Windows 构建预研

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：补齐 Windows MSVC 或 MinGW 构建预研，确认第三方 decoder 的兼容问题清单。
- 范围：CMake preset、GitHub Actions matrix 草案、问题记录。
- 验收：
  - 至少能产出明确的可行路径或阻塞清单。
  - 不要求首轮完成所有 decoder full profile。
- 风险：中到高。第三方库和符号导出规则可能需要后续专项处理。

### P3-3 TSan 与多实例压力测试

> 状态（2026-11-30）：**完成**。`Tests/SDK/multithread_stress.c` 校验同格式双实例
> 交错渲染逐字节一致 + 12 线程各自 handle 与单线程一致，接入 ctest；
> `sanitize-tsan` 预设 + CI `tsan` job（固定 Linux——较新 macOS 的 TSan 运行时在
> pthread_join 会 CHECK 失败）。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore。
- 目标：在 ThreadSanitizer 下运行多实例交错渲染和 12 路并行解码测试。
- 范围：测试用例、CI 手动任务、潜在 suppression 文档。
- 验收：
  - 同格式双实例交错 render 通过。
  - 至少 12 路不同实例并行 decode 通过。
  - 若第三方库存在已知全局状态，记录隔离策略或限制。
- 风险：中。可能揭示真实线程安全问题，修复应拆成后续单独任务。

## 优先级 P4

### P4-1 OrzMusic SDK 升级流程演练

> 状态（2026-11-30）：**完成**（runbook 落地）。`Docs/sdk-upgrade.md` 覆盖锁定
> 版本 → 三端制品校验 → 文档/断言同步 → 验证 → 缓存观察 → 回滚 → 检查清单，
> 并指向 `make check-sdk-docs`。真正的演练在 1.5.0 发布后按该文档走一遍。

- 建议模型：5.5 轻度。
- 仓库：OrzMusic。
- 目标：把 SDK 升级、校验、回滚和缓存失效流程整理成可重复 runbook。
- 范围：文档、可选 smoke 命令说明；不发布 SDK。
- 验收：
  - 文档包含升级前检查、更新锁文件、运行测试、观察缓存、回滚版本。
  - 明确哪些文件通常会变化，哪些生成物不应提交。
- 风险：低。适合作为熟悉项目的入门任务。

### P4-2 OrzMusic Web 回归样本清单

> 状态（2026-11-30）：**完成**。`Docs/web-regression-samples.md` 覆盖三条策略的
> 最小验证集、历史问题样本（YM 连切 / V2M 有声 / SC68 缓存 / AdPlug HSC / 大 XM）、
> 无自动化的交互项与 PR 记录模板；样本指向 conformance 夹具，不提交音频。

- 建议模型：5.5 轻度。
- 仓库：OrzMusic。
- 目标：把 directFile、wasmDecode、serverDecode 的代表曲目和预期行为固化到文档或测试夹具索引。
- 范围：文档、测试数据引用，不移动 CAS 原文件。
- 验收：
  - 每条样本包含格式、策略、是否应有声、是否支持 seek、历史问题备注。
  - 覆盖 YM 连续切歌、V2M 有声、SC68 服务端缓存、AdPlug HSC。
- 风险：低。注意不要提交大型音频文件。

### P4-3 文档同步检查

> 状态（2026-11-30）：**完成**。OrzMusic 侧新增 `script/check-sdk-docs.mjs` +
> `make check-sdk-docs`（已并入 `make test`）：锁文件版本必须出现在 AGENTS/README/
> Docs/orz-audio-core.md/format-support、Apple Package.swift 与断言、Android gradle
> 版本与 `DecoderManifest.kt` 中；缺一处就报文件。OrzAudioCore 侧由
> `check-release-readiness.mjs` 覆盖。

- 建议模型：5.5 轻度。
- 仓库：OrzMusic 与 OrzAudioCore。
- 目标：增加一个轻量脚本，检查 README、AGENTS、lock file 中的 SDK 版本是否一致。
- 范围：脚本、CI 或本地检查说明。
- 验收：
  - 当 `audio-core-sdk.lock.json` 升级后，文档版本遗漏会被提示。
  - 不阻断普通开发，建议先作为 warning。
- 风险：低。

### P4-4 raw 缓存键改为内容哈希 + SDK fingerprint

> 状态（2026-11-30）：**完成**（服务端 + Apple + Android 三端）。
> `SongResponse.sha256` 已暴露；客户端键统一为
> `raw/<sha256|id>/<sdk fingerprint>.<format>`，旧 `<id>.<format>` 不再读取。
> 容量上限/剔除仍未做（需要产品定策略，单列在 P4-4 风险里）。

- 建议模型：5.5 轻度。
- 仓库：OrzMusic（App / API）+ 三个客户端。
- 现状：Apple `NativePlayback.rawCacheURL()` 用 `\(song.id).\(format)`，Android `MediaCache` 用 `CacheKey.raw(song)` 同构；`cacheNamespace` 字段只写注释说「用于诊断」，没有进键。结果是 SDK 升级（decoder 修复）或同 id 内容变化时旧 raw 仍被复用。仓库口径是 CAS 只认 sha256。
- 目标：缓存键 = 内容哈希 + SDK fingerprint + format，且带容量上限剔除。
- 范围：
  - 服务端 song DTO 暴露 `sha256`（`Docs/api.md` 同步），客户端 `Models` 增加字段；
  - 三端 `CacheKey` 改为 `raw/<sha256>/<fingerprint>.<format>`（保留旧键清理）。
- 验收：
  - 升级 SDK 后旧 raw 不再命中（fingerprint 变化）；
  - 同 id 内容变化不会复用旧文件；
  - raw 缓存有容量上限 / 最近使用剔除。
- 风险：中。API 字段新增要对旧客户端兼容（可选字段）。不属 C ABI，不能指望 SDK 解决。

### P4-5 Apple 端消费 P0：恢复 seek 与 subsong

> 状态（2026-12-02）：**完成**（Apple + Android，随 Apple 0.5.0 / Android 0.9.0 发布）。
> Apple：进度条按 `SEEK | FAST_FORWARD` 判定，BP/NSF/YM 可拖动；多曲文件接入子歌菜单
> （`orz_get_subsong_info`）。Android：seek 统一交给 SDK（删掉客户端的重解码快进），
> 子歌列表经 `MediaSession` 自定义命令（`SUBSONGS` / `PLAY_SUBSONG`）接进正在播放页。

- 建议模型：5.5 轻度。
- 仓库：OrzMusic（`clients/apple`）。
- 目标：SDK v1.5.0 锁入后，把 Apple 端缺的两项能力补齐，并与 Android 对齐。
- 前置：SDK 1.5.0 发布并在 `clients/apple/Package.swift` 锁定新 checksum（P0-5）。
- 范围：
  - `NativePCMPlayer`：把「仅 `ORZ_CAP_SEEK` 才允许 seek」改成 `nativeSeek || fastForwardSeek`；
    注意 SID / V2M / MIDI / AHX / AdPlug 在 1.5.0 里 `fastForwardSeek: false`，仍然不显示进度条；
  - `AppModel` / `NowPlayingView`：按 `orz_get_subsong_info`（P0-4）列出子歌并切换；
  - hint 失效时记录 `stream_info.format_id`（P0-3），方便发现服务端标签错。
- 验收：
  - sc68 / nsf 在 iPhone 模拟器上能拖进度条且位置正确；
  - sid / nsf 能列出 > 1 个子歌并切换；
  - `scripts/test.sh` 与 `scripts/conformance.sh` 全绿。
- 风险：中。实时线程约束由 `NativePCMPlayer` 自己保证（P1-5 落地后这段代码会大幅缩小）。

### P4-6 绑定层热路径与 Apple 播放器生命周期

> 状态（2026-12-02）：**完成**（三端）。`NativePCMPlayer` 换成官方
> `OrzAudioCoreStream.PCMStream`（解码线程 + 有界 ring + 入队式 seek/subsong），
> 本端只留 sink/生命周期；scratch 分配、暂停停 engine、EOS 释放 session 都随封装
> 一起简化（这次还顺手修了交织格式导致 `AVAudioEngine.connect` 抛 ObjC 异常闪退）。
> Android 侧 `NativePcmPlayback` 同步收缩。Swift/Kotlin/TS 的 render-into-buffer
> 重载保留为可选优化（当前各自的调用点都已复用缓冲，无稳态分配）。

- 建议模型：5.5 轻度。
- 仓库：OrzAudioCore（绑定层）+ OrzMusic（`clients/apple`、`clients/android`）。
- 现状：
  - Swift 绑定每次 render 新分配 `[Float]`（`OrzNativeDecoder.render`，约每 46ms 一次）；Android 已预分配复用。
  - Apple `NativePCMPlayer` 暂停 = 只静音 engine，EOS 后 engine 永久运行（`finishOnce` 只置 `paused`），白耗电并占着 audio session。
- 目标：三端绑定都提供 render-into-buffer；Apple 暂停/EOS 释放或挂起 engine 与 `AVAudioSession`，恢复时重建。
- 范围：Swift / Kotlin / TS 绑定的 render 重载 + `NativePCMPlayer` 生命周期；不改 C ABI。
- 验收：
  - 压测 60s 无稳态堆增长；
  - 暂停后引擎停止运行（CPU 回落到空闲），恢复播放不爆音、位置不跳；
  - `-OrzStressSeek` 指标不低于现状。
- 风险：中。暂停/恢复涉及 device 切换测试，需真机验证。

## 推荐推进顺序

1. **P0-1 ~ P0-4**（OrzAudioCore，可拆给不同轻量模型并行，但必须同一次 release）→ **P0-5** 发布 ABI v1.1 并三端锁定。
2. ~~**P4-5** Apple 补齐 seek / subsong；**P4-6** 收敛 Apple 播放器生命周期~~ —— 已完成
   （2026-12-02，Apple 0.5.0 / Android 0.9.0）。
3. **P1-4** manifest 分组与标签，一次删掉三端手写映射。
4. **P1-5** 官方流式封装 + **P1-6** 解码统计，之后 `NativePCMPlayer` / `NativePcmPlayback` 收缩成平台 sink（同时删掉 Android 的 `seekByRendering`）。
5. **P4-4** raw 缓存键改 sha256 + fingerprint（跨 API 与三端客户端）。
6. **P2-6** 错误可恢复性分类；**P2-5** WAV 下沉（确认需求后再领）。
7. ~~**P2-7** 升级 vendored asap 8.0.0 → 8.0.1~~ —— 已完成（2026-12-30，OrzAudioCore 1.6.1）。
8. 原清单：P4-1 → P4-2 → P1-1 → P1-2 → P2-3 → P1-3 → P2-1 → P2-2 → P2-4 → P3-3 → P3-1 → P3-2。

## 交接模板

后续可以直接把下面模板交给轻度模型：

```text
请领取 Docs/backlog/orz-audio-core-backlog.md 中的任务 <任务编号>。
先阅读 README.md、Docs/orz-audio-core.md、Docs/backlog/orz-audio-core-backlog.md 和相关脚本。
只实现该任务范围内的内容，保留无关工作区改动。
完成后运行与任务相关的最小验证，并更新任务文档中的状态或备注。
不要发布 SDK，除非该任务明确要求并已通过本地验证。
```
