# 响应式口径（三端共用）

Web / Apple / Android 的宽窄屏适配必须用**同一套阈值与策略**，否则同一个窗口宽度
在三端会呈现不同的形态（2026-12-03 审计发现 Web 是 720、另两端是 840）。

单位换算：Web 用 CSS px、Apple 用 pt、Android 用 dp —— 在各自平台上都等于
"与设备无关的逻辑像素"，所以**数值可以直接对比**。

## 阈值表

| 层 | 阈值 | 窄侧行为 | 宽侧行为 | 代码位置 |
|---|---|---|---|---|
| **外壳** | **840** | 侧栏变成抽屉（汉堡打开，点遮罩/左滑关闭） | 侧栏常驻 | Web `@media(max-width:840px)`；Apple `RootView` `width >= 840`；Android `AppRoot` `maxWidth >= 840.dp` |
| **播放坞** | **840** | 单行：曲目 + 上一首/播放/下一首 + 时长 + 队列 | 三段：曲目 / 传输 / 时长·音量·队列 | Web `.dock-grid`；Apple `PlayerDock(wide:)`；Android `PlayerDock` 的 `compact` |
| **列降级** | **1000** | 隐藏专辑、大小、音量 | 全部显示 | Web `@media(max-width:1000px)`；Android `showAlbum` / `showSize` / `showVolume` |
| **正在播放** | **760** | 单栏（封面在上） | 双栏（封面 + 控制/声场） | Apple `NowPlayingView`；Android `NowPlayingScreen` |
| **手机档** | 720（Web）/ 560（Android 表格化） | 4 列 + 标题副行；Android 内容区 <560dp 时从表格切成两行卡片 | — | Web `@media(max-width:720px)`；Android `LibraryScreen` 的 `table` |

## 策略规则

1. **窄屏一律用抽屉侧栏**，不做"另一套导航"。
   - 打开：**左缘右滑**（起点在左缘 18pt/20dp 内、横向位移 > 40、纵向抖动 < 90），
     或点顶栏按钮。Apple 的判定在 `OrzMusicCore/DrawerGesture.swift`（有单测），
     Android 在 `AppRoot` 的 `detectDragGestures` 里用同样的阈值。
   - 手势层**只覆盖左缘那一条**，不要用整屏 overlay：会吃掉列表的点击
     （2026-12-03 三端都踩过：Apple 是 `simultaneousGesture` 顺带播放，
     Android 是 `fillMaxSize` 的手势 Box 挡住所有点击）。
   - 关闭：点遮罩、在抽屉上左滑、或选中任意一项。
   - 顶栏按钮**保留**：手势做不了辅助技术（VoiceOver / Switch Control），
     首启也需要一个可见入口。
   侧栏承载：品牌、全部曲目、分组、格式、服务器状态、队列、设置、刷新。
   2026-12-03 之前 Android 窄屏用的是底部 tab chips + 一行格式 chip，与 Web/Apple
   不同 —— 已列入待办（见下）。
2. **分组与格式二选一、格式优先**，三端各有 `BrowseFilter` / `selectGroup` 实现。
3. **降级只减不增**：宽 → 窄只隐藏次要列/次要控件，不新增导航层级。
4. **平台惯例可以保留**（写在这里，避免以后被当成 bug 修）：
   - 队列：Web / Android 是右侧抽屉，Apple 是 `sheet`；
   - 设置：Apple 是 `sheet`，Android 是 tab（Web 无独立设置页）。
5. 新增界面时**复用上表阈值**，不要引入新的魔法数字；确实需要新档位时先改这张表。

## 已知差异与待办

| 项 | 现状 | 计划 |
|---|---|---|
| ~~Android 窄屏导航~~ | ✅ 2026-12-03 已改为抽屉侧栏（汉堡 / 左缘右滑打开，点遮罩·左滑·选中·返回键关闭），复用 `Sidebar` 组件 | — |
| Android 信息架构 | 有艺术家 / 歌单 / 设置三个 tab，Web/Apple 没有 | 产品决策：要么三端补齐，要么收敛 |
| Web 无独立设置页 | 只有导入 / 快捷键 modal | 同上 |

## 验收方式

- Web：`Google Chrome --headless --window-size=<宽>`，在 1200 / 800 / 500 三个宽度各截一张图，
  确认 840 以下侧栏是抽屉、播放坞单行。
- Apple：`xcrun simctl io <udid> screenshot` + `-OrzOpenSidebar` / `-OrzAutoPlayFormat <fmt>`。
- Android：`library-*` / `nowplaying-*` 的 Roborazzi 截图 + 真机横竖屏各一次。
