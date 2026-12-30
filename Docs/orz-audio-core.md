# OrzAudioCore SDK

OrzAudioCore 是 OrzMusic 下沉的跨平台解码边界。SDK 只负责格式探测、元数据、subsong/seek 和 PCM 解码；播放设备、队列、HTTP、CAS 与 WAV 缓存仍属于应用层。

## 稳定接口

公共 ABI 位于 `orz_audio_core.h`，当前 ABI 为 1.0。所有公共结构都包含 `struct_size` 与 `abi_version`；调用端必须先填写这两个字段。ABI major 不一致时返回 `ORZ_ERROR_ABI_MISMATCH`。

句柄拥有创建后仍需使用的输入字节，因此调用端在 `orz_decoder_create_memory` 返回后即可释放输入。不同句柄可以并行，同一句柄由调用端串行访问。PCM 输出为 decoder 原生采样率、interleaved float32，SDK 不做隐式重采样。

旧的 `orz_load/orz_render` 和早期 handle API 只作为一个迁移周期的兼容入口。新代码必须使用 `orz_decoder_create_memory`、`orz_decoder_get_stream_info` 和 `orz_decoder_render_f32`。

## 能力与版本

`decoder-manifest.json` 是 decoder ID、版本、分类、profile 和导航能力的单一数据源。manifest 由 OrzAudioCore 独立仓库管理。

`orz_build_info()` 返回 SDK semver、ABI 和缓存 fingerprint；OrzMusic 服务端把 fingerprint 写入 PCM WAV 缓存键。

播放策略不属于 SDK。`directFile/wasmDecode/serverDecode` 由 OrzMusic 根据浏览器能力和性能要求决定。

## 构建与消费

OrzAudioCore 的 CMake 构建、WASM 编译和 SDK 打包在独立仓库 [OrzGeeker/OrzAudioCore](https://github.com/OrzGeeker/OrzAudioCore) 中完成。OrzMusic 通过 Release artifacts 消费已发布的 SDK：

```bash
# 安装/更新服务端 SDK
./script/update-audio-core-server.sh

# 安装/更新 Web WASM SDK
./script/update-audio-core-web.sh

# Swift Package 产品
swift build --product OrzAudioCore
```

`orz_build_info()` 返回的 SDK fingerprint 由 OrzMusic 写入 PCM WAV 缓存键，升级 SDK 后旧缓存自动失效。CMake 输出 `OrzAudioCore::OrzAudioCore` target；Swift 使用 `AudioDecoder`。

## 发布规则

- ABI 破坏性修改：major。
- 新格式、能力或向后兼容字段：minor。
- decoder 修复：patch。
- OrzMusic 通过 `audio-core-sdk.lock.json` 固定依赖 SDK 版本；升级后旧缓存因 fingerprint 变化自动失效，可通过依赖版本直接回滚。

## 后续任务

不阻塞 OrzMusic 当前功能的 SDK 独立发布增强项，已拆分到 [OrzAudioCore 后续任务清单](backlog/orz-audio-core-backlog.md)。这些任务可逐项交给 5.5 轻度模型推进，主要覆盖 ABI 报告、消费者示例、安全测试、性能基线、SBOM、iOS/Android/Windows 平台验证和 OrzMusic 升级流程文档。

2026-11-30 Apple 客户端迁入后做了三端对照，该清单新增了 `下沉边界` 与 `优先级 P0`：

- `P0-1` seek 快进兜底、`P0-2` 文件/mmap 创建入口、`P0-3` `stream_info.format_id` + probe 回退、`P0-4` subsong 元数据，
  打包成一次 ABI v1.1 minor 发布（`P0-5`）。
- 这些不再是「不阻塞当前功能」的增强项：Apple 端缺 seek 与 subsong 就是 SDK 数据/语义缺口造成的。
- 仍不在下沉范围：播放策略、队列、HTTP、CAS、格式分组呈现、平台音频 sink 与 UI。

### ABI 1.1（OrzAudioCore 1.5.0 引入，1.6.1 沿用）

OrzAudioCore 1.6.1 已发布（ABI 仍为 1.1；相比 1.6.0 为补丁版本，仅把 vendored ASAP 从
8.0.0 升到 8.0.1，满足上游许可回复中的版本要求，ABI 与格式清单不变，full/server
fingerprint 随版本更新），OrzMusic 的 `audio-core-sdk.lock.json`、Apple `Package.swift`
与 Android 产物都已锁到该版本：

- `orz_decoder_create_file_v1()`：直接从文件/mmap 创建，客户端不必整文件进内存。
- `orz_stream_info.format_id`：报告实际打开用的格式；`format_hint` 变成提示，猜错会自动 probe。
- `orz_get_subsong_info()`：子歌标题/时长/是否默认；NSF/SPC/SID/SAP/SC68 已有数据。
- `ORZ_CAP_SEEK_FAST_FORWARD`：`orz_decoder_seek()` 对无原生 seek 的格式改用「重建 + 渲染丢弃」，
  超出时长的目标钳到末尾。SID / V2M / MIDI / AHX / AdPlug 声明为不可用（渲染慢，进度条会卡），
  Apple 端因此仍不显示这些格式的定位控件。
- `stream_info` 结构追加字段，旧 `struct_size` 调用端继续可用。
- **调用约定（Web/WASM）**：`orz_decoder_seek()` 的 `position_ms` 是 `uint64_t`。
  Emscripten 用 `WASM_BIGINT` 编译，JS 侧必须传 **BigInt**（`BigInt(ms)`）；
  传 Number 会抛 `Cannot convert … to a BigInt`。`orc_decoder_select_subsong_v1()`
  是 `uint32_t`，照旧传 Number。

消费口径：定位控件用 `ORZ_CAP_SEEK | ORZ_CAP_SEEK_FAST_FORWARD` 判断，不要只看 `SEEK`；
子歌默认项以 `ORZ_SUBSONG_FLAG_DEFAULT` 为准，不要假设索引 0。
