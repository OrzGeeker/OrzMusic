# 列表行状态槽（三端统一）

曲库列表每一行最前面有一个固定宽度的**状态槽**。它只渲染**一种**东西，绝不叠加
（2026-12-03 真机反馈：Apple 把跳动条叠在封面里的 O 形标上，两个图形糊在一起）。

## 三种状态

| 状态 | 渲染 | 颜色 |
|---|---|---|
| 非当前行 | 播放三角（Apple 端是格式封面 tile，里面是 O 形标） | muted |
| 当前行 · 播放中 | **5 根跳动柱** | accent（薄荷） |
| 当前行 · 暂停 | 同样的 5 根柱，**静止**、高低错落（5/9/6/11/7） | muted |

统一的尺寸与动画参数：

- 柱宽 **2**（pt / dp / px），间距 **1.5**，活动高度 **4–11**
- 动画用 `sin(t·7 + i·1.1)` 驱动，周期约 **0.6s**，相邻柱相位差 0.18
- `prefers-reduced-motion` / Reduce Motion 时静止（Web 走全局 CSS，Apple/Android 读系统设置）

## 交互

| 操作 | 行为 |
|---|---|
| 单击行 | 播放该曲目 |
| 单击**当前行** | 播放 / 暂停切换 |
| 单击行首状态槽 | 与单击行相同（Web 是独立 `<button>`，其余两端整行一个点击区） |
| 键盘 Enter | 同单击行 |

实现位置：

| 端 | 状态槽 | 交互 |
|---|---|---|
| Apple | `CoverArt(state:)` + `PlayingBars` | `AppModel.playOrToggle` |
| Android | `SongRow` 的 30dp 前导位 + `PlayBars(active:)` | `AppViewModel.playOrToggle` |
| Web | `.row-play-state`（`.is-playing` / `.is-paused`） | `rowAction(song)` |

## 列表分页

三端都**滚到接近底部自动加载下一页**，并保留手动入口作兜底：

| 端 | 触发 | 阈值 |
|---|---|---|
| Web | `window` scroll | 距底 < 240px |
| Apple | `onScrollGeometryChange` | 距底 < 240pt |
| Android | `LazyListState` 的 `derivedStateOf` | 倒数第 4 条可见 |

共同守卫：搜索中不自动加载、正在加载时不重复触发、`songs.count >= total` 时停止。

## 验收清单

- 播放一首 → 该行状态槽变成跳动柱，其它行仍是三角/封面
- 暂停 → 同一行变成静止柱（不是消失、也不是回到三角）
- 点当前行 → 播放/暂停切换；点别的行 → 换歌
- 列表滑到底 → 自动续页；底部按钮只在失败或想手动时用
