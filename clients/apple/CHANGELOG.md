# 更新日志 · OrzMusic Apple 客户端

Apple 客户端版本独立于服务端和 Android。版本唯一来源是
[`version.properties`](version.properties)，发版入口是
`bash scripts/apple-release.sh`。

## [Unreleased]

### 变更

- 解码核心升级到 **OrzAudioCore 1.6.0（ABI 1.1）**：`Package.swift` 锁新 checksum（`1817d745…`），
  macOS slice 变成 `arm64_x86_64` 通用二进制，Intel Mac 可用。
- 解码核心升级到 **OrzAudioCore 1.5.0（ABI 1.1）**：`Package.swift` 锁新 checksum，
  `conformance.sh` 的比对版本改为从 `Package.swift` 派生，不再手写两份。
- raw 文件缓存键改为 `raw/<sha256|id>/<sdk fingerprint>.<format>`（内容哈希 + 指纹），
  旧 `<id>.<format>` 不再读取；解码器升级后旧缓存自动失效。
- 原生播放器：解码块复用 scratch，不再每块分配 `[Float]`；暂停 1.5s 后停 `AVAudioEngine`，
  EOS 释放 engine 与 `AVAudioSession`，位置/时长保留。
- 定位：进度条按 `ORZ_CAP_SEEK | ORZ_CAP_SEEK_FAST_FORWARD` 判定，BP/NSF/YM 可拖动；
  SID/V2M/MIDI/AHX/AdPlug 仍隐藏（manifest 明确不快进）。
- 子歌：多曲文件（NSF/SID/SC68/D00…）在正在播放页可切换子歌，标题/默认项来自
  `orz_get_subsong_info()`。
- 播放器实现换成官方 `OrzAudioCoreStream.PCMStream`（解码线程 + 有界 ring + 入队式
  seek/subsong），`NativePCMPlayer` 只保留 AVFoundation sink 与生命周期；
  `Sources/OrzAudioCoreStream` 从锁定的 SDK 制品同步，CI `--check` 防漂移。

## [0.4.1] - 2026-11-30

- 从 [EasyApple](https://github.com/EasyIndie/EasyApple) `1189810` 的
  `apps/OrzMusic` 迁入 `clients/apple`；迁移提交是 refactor，不改变版本。
- SwiftUI iOS/macOS 客户端、OrzAudioCore v1.4.0 full 流式解码、
  Swift Testing / conformance / 真机冒烟链路随源码一起迁移。
- 构建、单测、打包脚本改为本目录自洽，不依赖 EasyApple 的 `tools/`。
