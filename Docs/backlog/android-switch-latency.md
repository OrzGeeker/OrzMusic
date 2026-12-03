# Android 切歌延迟：剩余 ~150ms 的定位与后续

状态：**定位完成，未继续优化**。切歌延迟已经从 356ms 降到 221ms（快速连切）／
~285ms（单次点击）。剩下的大头是「切歌那一刻的 Compose 重组」，需要单独一轮
profiling 才能定向优化，不能盲改。

- 上游数据与已做的优化：[`../performance.md`](../performance.md)
- 相关代码：`clients/android/app/.../ui/AppViewModel.kt`（`startSong` /
  `startNative`）、`player/SwitchTrace.kt`、`player/MainLagProbe.kt`

## 已经排除的方向

| 猜想 | 结论 | 证据 |
|:--|:--|:--|
| Media3/MediaSession 命令管线 | 已优化（同进程直连），但**单次点击**那一组没变快 | `-e direct_player 0` 同参数 A/B 两条路都是 ~300ms |
| 引擎收尾（`join` + `AudioTrack.release`） | 真瓶颈之一，已改为异步（136ms → ~0） | 快速连切 327ms → 221ms |
| 声场刷新限帧 | **没有收益，不要做** | 播放中主线程排队延迟中位只有 **10ms**（`-e main_lag 1`） |

## 剩余开销的定位（2026-12-03）

`MainLagProbe` 从后台线程每 250ms 往主线程 post 空任务，量排队延迟：

| 场景 | 主线程排队延迟 median / p90 | 切歌延迟 median / avg |
|:--|--:|--:|
| 播放中、6 秒切一次（声场在跑） | 10ms / 71ms | — |
| 快速连切（1.2 秒一次） | 43ms / 153ms | 285ms / 330ms |
| **UI 停掉（按 HOME）后连切** | 无 | **137ms / 160ms** |

结论：**~150ms 是切歌那一下的 UI 重组**（UI 可见 285ms vs 不可见 137ms）。
连续动画不背这个锅（播放中排队只有 10ms）。

`SwitchTrace` 的对照也支持这一点：`rawFor` 在 IO 线程 19ms 就完成，
但协程回到主线程要等 200ms；`native-ready` 的 `handler.post` 同样排队 100–200ms。

## 下一步（需要单独一轮）

1. **先 profiling，再改**：用 Compose 的 recomposition 统计（或
   `Debug.startMethodTracing` + Perfetto）找出切歌时最贵的 composable。
   可疑顺序：正在播放页（模糊/渐变）> 播放坞 > 列表行。
2. 定位后再考虑：
   - 把 `UiState` 拆小（`current` / `queue` / `isPlaying` 分开订阅），
     避免一次 `copy` 让所有读者重组；
   - 切歌时不要带上整份 `queue` 列表；
   - 正在播放页的模糊/渐变改成静态或降低分辨率。
3. 每次改完都用同一套口径复测：`-e stress_gap_ms 2000`（单次点击）与
   默认 250ms（快速连切），并附 `-e main_lag 1` 的主线程排队数据。

## 验收口径（不要改）

- 快速连切：3 轮 × 22 格式，断言不崩溃；median/avg 记进 `Docs/performance.md`
- 单次点击：`-e stress_gap_ms 2000`，median 记进同一张表
- 任何「变快了」的结论都必须有 `-e direct_player 0` 或 HOME 对照，避免把 UI 噪声当收益
