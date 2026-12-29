# 待推进文档

本目录收纳已经形成方向、但尚未完成落地的计划和任务清单。上层 `Docs/` 保留稳定项目说明、运行迁移指南和能力边界文档。

| 文档 | 内容 |
|:-----|:-----|
| [orz-audio-core-backlog.md](orz-audio-core-backlog.md) | OrzAudioCore SDK 后续任务清单。含 2026-11-30 Apple 客户端迁入后的三端对照结论（`下沉边界`）与 `优先级 P0` 下沉任务。 |
| [android-pcm-streaming.md](android-pcm-streaming.md) | Android 从「整曲转 WAV」改为 `PcmStream` + `AudioTrack` 流式播放。**已实现**（含 Media3 `SimpleBasePlayer` 桥），WAV 死代码已删；验收状态见文末表格（只剩一次真机回归：首播数字 + 后台/锁屏组合，步骤也写在里面）。 |
| [streaming-roadmap.md](streaming-roadmap.md) | 真流式播放的评估与阻塞项清单。**结论：不做全面流式**（p50 曲目 40KB，74% < 100KB，流式净收益 ≈0；服务端解码只作兜底）。附录保留 `S/K/C/T/A` 编号任务，供大文件窄场景启用时参考；已知偏离 `W-1`（Web 的 sc68 走了服务端解码）**已修**（2026-12-03）。 |
| [android-switch-latency.md](android-switch-latency.md) | Android 切歌剩余 ~150ms 的开销定位与后续优化（声场限帧已排除、重组待 profiling）。含 `MainLagProbe` 用法与三组对照数据。 |
| [easyindie-infra-reuse.md](easyindie-infra-reuse.md) | 2026-12-30 调研：对照 EasyIndie 三个基建仓（EasyRelease / EasyApple / EasyAndroid），列出构建发布流程中可复用/可下沉的项（Apple 上架链路、store-preflight、Conventional Commits 发版）与明确不复用的边界。 |
| [web-client-split-evaluation.md](web-client-split-evaluation.md) | Web 与 Vapor 的目录/部署拆分评估。**结论:暂不做**(只拆目录拿不到收益,反而让部署变复杂);列了重开的触发条件。 |

推进约定：

- 每次只领取一个文档中的一个任务编号。
- 优先保持任务边界，避免把相邻任务合并成大改动。
- 完成后同步更新对应任务状态、验收记录和必要的上层文档引用。

已完成的计划移至 [`../archived/`](../archived/) 保存，不继续作为待办领取。
