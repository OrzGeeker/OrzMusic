# 更新日志 · OrzMusic Android 客户端

客户端版本独立于服务端(根目录 `VERSION`)。发版入口:
`bash clients/android/scripts/android-release.sh`。

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。

## [Unreleased]

### 性能

- **切歌不再等引擎收尾**：`NativePcmPlayback.release()` 里的 `join` +
  `AudioTrack.release()` 在 TV 上实测 136ms，而且卡在**下一首**的起播路径上。
  现在主线程只标记停止，收尾交给 `orz-native-reaper` 线程（幂等，只做一次）。
- **同进程直连播放器**（`PlaybackBridge`）：切歌不再走 `MediaController` 的
  `stop / clearMediaItems / setMediaItem / prepare / playWhenReady` 五条异步命令。
  `MediaSession` 仍挂在同一个 `Player` 上，通知栏/锁屏行为不变。
- **端到端**：快速连切 median 327ms → **221ms**、avg 355ms → **284ms**
  （3 轮 66 次，TCL TV）。单次点击那组用 `-e direct_player 0` 做了 A/B，
  两条路都是 ~300ms —— 那部分开销在主线程（声场刷新 + 重组），已记进
  `Docs/performance.md` 作为下一步。
- 新增 `MainLagProbe`（`-e main_lag 1`）：后台线程往主线程 post 空任务，量排队延迟。
  实测播放中中位 10ms（声场不是瓶颈）、连切时 43ms；**UI 停掉后切歌延迟从 285ms 降到
  137ms**，证明剩余开销在切歌那一刻的重组上（详见 `Docs/performance.md`）。
- 新增 `SwitchTrace`（`OrzPerf` 日志）把切歌拆成
  `stop / rawFor / switchTo / decoder / sink / native-ready / isPlaying`；
  新增 `-e stress_gap_ms` 用于量「单次点击」而不是「快速连切」的延迟。

- **预热下一首的解码器**（`WarmDecoders` + `core/util/WarmHandles`）：open 才是首播的
  固定成本（TV 上 xm 121ms、sc68 618ms）。实测 3 轮 66 次切歌：median 356ms → **327ms**、
  avg 386ms → **355ms**；预热后阶段拆解只剩 ~84ms（下载 40 + 准备 38 + 起流 6），
  端到端剩下的 ~240ms 在 Media3/MediaSession 命令管线里，不是解码。
  交接状态机有 8 个单测覆盖（等进行中的 open / 不误伤下一首 / 超时清理 / 幂等销毁）。

- **同一首原始文件不再被下载两次**：预热和 `play()` 会同时要同一个 raw 文件，以前
  两边都看不到缓存、各发一次请求 —— TV 上实测同一首 `it` 被下两次、各 ~500ms
  （`OrzPerf` 日志 `rawFor cached=false ms=507` ×2）。新增
  `core/util/SingleFlight`，`MediaCache.rawFor` 用它合并同 key 下载。
- **预热深度 1 → 2**：模块文件几十 KB，多拉一首的代价远小于切歌等待。
- **声场复用缓冲**：`VisualizerAudioProcessor` 不再每块 PCM 新建
  `ByteArray`/`FloatArray`，降低音频线程 GC 压力。

### 修复

- **抽屉的左缘手势层盖住整屏**：手势 Box 是 `fillMaxSize()` 且在最上层，会把列表的
  点击全部吃掉。改成只盖左缘 **20dp** 的一条，其余区域点击照常。
- **分组不能再点取消**：侧栏分组行与窄屏 chip 现在都支持"已选中整组时再点取消"，
  与 Apple / Web 一致。

### 新增

- **按分类筛选**：侧栏的分组标题（模块音乐 / 复古主机 / 芯片与合成 / 常规音频）
  现在可点，点它按整组过滤（`GET /api/songs?group=…`），再点一次取消；
  窄屏把分组放到格式 chip 行最前面，手机也能按分类筛。筛选语义集中在
  `core/browse/BrowseFilter`（格式与分组二选一、格式优先），与 Apple 端一致。
  分组标题以前只是 `Text` 标签，点了没反应。

### 变更

- **窄屏改成抽屉式分类侧栏**：与 Apple / Web 一致 —— 顶栏左上角汉堡或**左缘右滑**打开
  （起点 28dp 内、横向 > 40dp、纵向抖动 < 90dp），点遮罩 / 抽屉上左滑 / 选中任意项 /
  系统返回键都会收起。宽屏仍是常驻侧栏，同一套 `Sidebar` 组件。
- **分组计数与列表一致**：`extraGroups` 不再覆盖 `ahx`/`thx`（它们在清单里已有正确分组），
  并优先使用 `/api/songs/formats` 返回的 `group` —— 与 Apple 端同一个修法，
  解决侧栏「复古主机」比列表少 63 首的问题。
- **进度条轨道 4dp → 3dp**：与 Web（3px）、Apple（2.5pt）同一观感；触摸区域不变。
- **设置页分组标题统一**：14sp 半粗 → 10sp 加粗 + 字距，和侧栏/列表的分组标题一致。
- **播放指示对齐三端**：`PlayBars` 从 3 根静态柱改成 **5 根动画柱**（0.6s 周期），
  暂停时静止成高低错落的一排（原来是 `●` 圆点）；点当前行 = 播放/暂停切换
  （`playOrToggle`）。口径见 `Docs/row-states.md`。
- **列表滑到底自动加载**：`LazyListState` 倒数第 4 条可见时自动 `loadMore`，
  与 Web（240px）/ Apple（240pt）同一策略；底部按钮保留作兜底。
- **去掉顶栏重复的队列入口**：只保留播放坞里的队列按钮。
- **响应式阈值与另两端对齐**：正在播放双栏从 900dp 降到 **760dp**（与 Apple 一致）、
  播放坞紧凑档从 760 提到 **840dp** 并显示时长（Web/Apple 窄屏都有）、
  专辑/大小列从 800 提到 **1000dp**、音量从 980 提到 **1000dp**。
  口径见 `Docs/responsive.md`。

## [0.9.0](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.13...android-v0.9.0) - 2026-12-02

### 新增

- **子歌切换**：多曲文件（NSF / SID / SC68 / D00）在「正在播放」显示
  `♪ 当前子歌 · 总数` 胶囊，点开是子歌列表（标题 + 时长 + 勾选）。列表只在
  `PlaybackService` 的解码器句柄上，所以走两条 `MediaSession` 自定义命令
  （`SUBSONGS` / `PLAY_SUBSONG`）往返；数据源和 Apple 客户端同源：
  `orz_get_subsong_info()` → `SubsongInfo` ([a71a318](https://github.com/OrzGeeker/OrzMusic/commit/a71a318))
- 直接消费官方 `OrzAudioCore` AAR，删掉仓库内重复的 `audio-kit` JNI 包装
  （−96 文件 / −9.3k 行）；profile 收进 `clients/android/core/decoder-profile.json`
  ([8965549](https://github.com/OrzGeeker/OrzMusic/commit/8965549))

### 变更

- 解码核心升级 **OrzAudioCore 1.6.0**（ABI 1.1）：AAR、`decoder-profile.json`、
  生成的 `DecoderManifest.kt` 同步；`CACHE_NAMESPACE` 变为
  `orzaudio-1.6.0-full-a107c62bbe34`，旧的 raw/WAV 缓存自动失效
  ([26f8900](https://github.com/OrzGeeker/OrzMusic/commit/26f8900))
- 定位统一交给 SDK：`NativePcmPlayback.seekTo` 删掉客户端自己的「重解码快进」，
  直接调 `PcmStream.seekTo`（ABI 1.1 的 `ORZ_CAP_SEEK_FAST_FORWARD` 在 C 层做）
  ([ee60156](https://github.com/OrzGeeker/OrzMusic/commit/ee60156))

### 修复

- `PlaybackService` 在 `onConnect` 里显式放行自定义命令 —— 否则本进程
  `MediaController.sendCustomCommand` 会被拒，子歌列表拿不到 ([a71a318](https://github.com/OrzGeeker/OrzMusic/commit/a71a318))
- instrumented 用例里残留的 `forceSkipSeek` / `lastSeekUsedSkip` 引用（CI 只编译
  不跑，之前的删除漏改）([a71a318](https://github.com/OrzGeeker/OrzMusic/commit/a71a318))

## [0.8.13](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.12...android-v0.8.13) - 2026-11-22

### 修复

- fix(android): 修掉 0.8.11 升 OrzAudioCore 1.3.1 时漏改的版本口径 (#66) ([40fd08d](https://github.com/OrzGeeker/OrzMusic/commit/40fd08d))

设置页「解码：」后面显示的核心版本之前还停在 `1.3.0`：这个字符串来自
`decoder-profile.json` 的 `sdk` 字段（经 `gen-core-manifest.py` 生成），
而 0.8.11 换核心时只改了 lock 与上游 manifest。现在显示
`OrzAudioCore 1.3.1`，与随包 `liborzaudio.so` 的 `orz_build_info()`
（`orzcore-1.3.1-m1`）一致，真机用例 `buildInfoMatchesLockedSdkVersion`
也恢复通过。`THIRD_PARTY_NOTICES.md` 里随包分发的 SDK 版本一并改成 1.3.1。

## [0.8.12](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.11...android-v0.8.12) - 2026-11-22

### 修复

- fix(android): 不再对外提供快退/快进，左右键不会再偷偷改进度 ([64aff3c](https://github.com/OrzGeeker/OrzMusic/commit/64aff3c))

进度条自身早已没有任何方向键处理（0.8.10 起），但**媒体会话的传输控制**还在：
`COMMAND_SEEK_BACK/FORWARD` 一直对外宣称支持，Pico 把十字键映射成快退/快进后，
Media3 就会调 `seekBack()/seekForward()` 真的改位置（实测 `6016ms → 24018ms`）。
现在命令表里去掉这两个，`handleSeek()` 也兜底忽略。

需要 −5 / −15 / +5 / +15 秒请用正在播放页的按钮（走 `seekTo`，不受影响）。

## [0.8.11](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.10...android-v0.8.11) - 2026-11-22

### 修复

- fix(android): 升级 OrzAudioCore 1.3.1（adplug 可解）+ 切歌进度彻底归零 ([53cc258](https://github.com/OrzGeeker/OrzMusic/commit/53cc258))
- chore(deps): Swift 侧 DecoderManifest 同步到 1.3.1 ([9c33f69](https://github.com/OrzGeeker/OrzMusic/commit/9c33f69))

**解码核心升到 OrzAudioCore 1.3.1**：`amd` / `d00` / `hsc` / `rad` 四个 adplug
格式之前在 Android 上直接报「格式不支持或数据损坏」——adplug 包装依赖 `/tmp`
（Android 没有）。真机复查 22 个原生格式各一首真歌，现在**全部能播**。

**切歌不再带上一首进度**：进度条的拖动预览按歌曲 id 重置，位置轮询只认
「播放器当前条目 == 界面歌曲」，`MEDIA_NEXT` 实测 `6009ms → 1ms`。

## [0.8.10](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.9...android-v0.8.10) - 2026-11-22

**左右键调进度整条下线。** 这条线试了三版（0.8.4 走 Compose 焦点、0.8.8 走
Activity 层命中判定、0.8.9 覆盖摇杆轴合成）都没能在真机上稳定生效，还把 0.8.6
已经验收的丝滑拖动带坏了。

进度条回到 0.8.6 的形态，只保留三种交互：**点击轨道**、**拖动（本地预览 +
松手 seek 一次）**、**射线悬停 + 扳机跳到落点**。要 ±5s/±15s 请用正在播放页的
四个按钮（它们走 `vm.seekBy`，一直可用）。

保留 0.8.9 里与左右键无关的修复：切歌会先停旧播放、进度立即归零，不再把上一首
的进度带到新歌。

### 移除

- revert(android): 下线左右键调进度，进度条回到拖动/点击/射线确认 ([a2cd3cb](https://github.com/OrzGeeker/OrzMusic/commit/a2cd3cb))

## [0.8.9](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.8...android-v0.8.9) - 2026-11-22

两个真机问题，根因都很具体：

1. **左右键调进度仍不工作**：Pico 的十字键是以 `SOURCE_JOYSTICK` 轴值送进来的，
   `dispatchGenericMotionEvent` 合成 DPAD 键时用 `sendTapKey()` 直接
   `super.dispatchKeyEvent(...)`，绕过了 0.8.8 在 `dispatchKeyEvent` 里的判定。
   现在判定收口成 `SeekBarZones.seekByDirectionKey()`，两条路共用。
2. **切歌时进度条带着上一首的进度**：换歌要先下载/准备新文件，这期间旧播放还在跑，
   界面轮询读到的仍是旧位置。现在 `startSong()` 先 `playback.stop()`，并且
   `state.current?.id` 一变就把界面进度归零、时长先用服务端值顶上。

### 修复

- fix(android): 摇杆轴合成的左右键也能调进度；切歌时进度归零 ([07c28b2](https://github.com/OrzGeeker/OrzMusic/commit/07c28b2))

## [0.8.8](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.7...android-v0.8.8) - 2026-11-22

拖动已经顺了。这轮修「左右键调进度」：真机实测按方向键时进度条**拿不到 Compose
焦点**（logcat 里一条 `focus@` 都没有），方向键全被「移动焦点」吃掉。

现在射线指着进度条时，`MainActivity.dispatchKeyEvent` 直接判定命中区并 ±5s
（`SeekBarZones` 用窗口坐标注册），不再依赖焦点；射线不在进度条上时按键原样
交回 Compose 做焦点移动。

### 修复

- fix(android): 射线指着进度条时左右键直接 ±5s ([254d718](https://github.com/OrzGeeker/OrzMusic/commit/254d718))

## [0.8.7](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.6...android-v0.8.7) - 2026-11-22

拖动已经顺了（0.8.6）。本轮处理「左右键调整进度不工作」：左右键只在进度条
**有焦点**时生效（否则会把 Compose 的方向键导航抢掉），所以先把它变成可观测的
——`OrzSeek: focus@dock|nowplaying` / `key@… <key>` / `seekBy@… ±5000`，
并且进度条获得焦点时轨道 4→6dp、滑块 6→8dp，头显里一眼能看出来。

### 修复

- fix(android): 进度条左右键可诊断 + 焦点可见 ([f297911](https://github.com/OrzGeeker/OrzMusic/commit/f297911))

## [0.8.6](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.5...android-v0.8.6) - 2026-11-22

0.8.5 之后拖动进度条能 seek 了，但**拖的时候一卡一卡**：每个 pointer-move 都
`onSeek` → 会话主线程 → pause/flush/解码器 seek，一次拖动几十次把主线程堵住。

现在拖动只在**松手时 seek 一次**，拖动过程只用本地预览跟手画；播放器侧改成
异步、只保留最新目标的 seek 队列。`OrzSeek` 日志也细分到 `pointer@`/`tap@`/
`dragStart@`/`dragEnd@`/`dock.onSeek`/`asyncSeek`，方便继续定位主页那条进度条。

### 修复

- fix(android): 拖动进度条只在松手时 seek 一次，拖动过程本地预览 ([aa5b425](https://github.com/OrzGeeker/OrzMusic/commit/aa5b425))

## [0.8.5](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.4...android-v0.8.5) - 2026-11-22

0.8.4 之后仍有一个真问题：拖动进度条时音乐不跳、进度条立刻弹回原位。
用真歌定位到——`orz_decoder_seek` **只有 openmpt 系**实现（`mod/xm/it/s3m/mo3/mtm`），
`sc68 / sid / gme` 这些的 capabilities 里没有 `ORZ_CAP_SEEK`，调用直接返回不支持，
所以「有的歌能拖、有的拖了弹回去」。

现在不支持 seek 的格式改用**重解码快进**（重开解码器把 PCM 渲染丢弃到目标位置）：
实测 sc68 跳 90 秒只要 ~22ms（约 4000x 实时），用户视角没有区别。
真机验证 `mod` → `applied=true`、`sc68` → `applied=true skipRender=true now=90000`。

### 修复

- fix(android): 不支持 seek 的格式改用「重解码快进」，进度条不再弹回原位 ([7041300](https://github.com/OrzGeeker/OrzMusic/commit/7041300))

## [0.8.4](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.3...android-v0.8.4) - 2026-11-22

0.8.3 让进度条「看起来能交互」了，但射线确认/拖动之后音频不跳位置、进度也不更新。
根因是 `SeekBar` 把 `onKeyEvent` 写在 `.focusable()` 之后 —— Compose 只把按键
冒泡给焦点节点的祖先 modifier，所以进度条一直收不到按键（原有的左右键 ±5s 也是死的）。

### 修复

- fix(android): 修好进度条的按键处理顺序，确认键按射线落点 seek ([916b68d](https://github.com/OrzGeeker/OrzMusic/commit/916b68d))

## [0.8.3](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.2...android-v0.8.3) - 2026-11-22

真机上量了四项（PICO A8110）：seek `1530 → 30000 → 30786ms` 正常、声场峰值 `0.419`、
首播 `play→playing=140ms`、切歌后无 `orz-pcm*` / `orz-native*` 残留线程 —— 解码与播放
引擎都没问题。本次修的是交互与观感。

### 修复

- fix(android): 进度条支持射线落点确认，声场柱快起慢落并放大 ([667d1ae](https://github.com/OrzGeeker/OrzMusic/commit/667d1ae))

### 其他

- chore(android): 播放路由写进 logcat，并记录 MediaSession 丢 tag 的坑 ([c9677e8](https://github.com/OrzGeeker/OrzMusic/commit/c9677e8))
- ci(android): 预热并缓存 Robolectric 的 android-all，避免 MavenArtifactFetcher 抽风 ([42b61e0](https://github.com/OrzGeeker/OrzMusic/commit/42b61e0))

## [0.8.2](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.1...android-v0.8.2) - 2026-11-21

### 修复

- fix(android): 格式 id 改走 MediaMetadata.extras,模块音乐不再被丢给 ExoPlayer ([3a5dff5](https://github.com/OrzGeeker/OrzMusic/commit/3a5dff5))

## [0.8.1](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.8.0...android-v0.8.1) - 2026-11-21

本次只换解码核心版本：`liborzaudio.so` 由 OrzAudioCore **1.3.0** 资产重建
（23 个格式不变，`orz_build_info()` 变成 `orzcore-1.3.0-m1`，旧 WAV 缓存自动失效），
并补上设备端冒烟测试。

### 其他

- test(android): 设备端冒烟测试验证 23 格式与 JNI 解码链路 ([e8f6d5d](https://github.com/OrzGeeker/OrzMusic/commit/e8f6d5d))
- docs(android): 记录 OrzAudioCore 1.3.0 已发布的 Android 资产与升级流程 ([12d18be](https://github.com/OrzGeeker/OrzMusic/commit/12d18be))
- chore(deps): 升级 OrzAudioCore 到 1.3.0 并用上游资产重建 liborzaudio.so ([ee43d7f](https://github.com/OrzGeeker/OrzMusic/commit/ee43d7f))

## [0.8.0](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.7.1...android-v0.8.0) - 2026-11-21

### 不兼容变更

- feat(android)!: 许可证改为 GPL-3.0-or-later 并补上架合规检查 ([620cc96](https://github.com/OrzGeeker/OrzMusic/commit/620cc96))

### 新增

- feat(android): 设置页增加开源许可与源码入口 ([2e6c5d2](https://github.com/OrzGeeker/OrzMusic/commit/2e6c5d2))
- feat(android): 用 PcmStream + AudioTrack 流式播放模块音乐 ([731f60e](https://github.com/OrzGeeker/OrzMusic/commit/731f60e))
- feat(android): 消费上游 Android SDK 资产，liborzaudio.so 覆盖 23 个格式 ([642ed8d](https://github.com/OrzGeeker/OrzMusic/commit/642ed8d))
- feat(android): 运行时探测解码能力并按 native-first 路由 ([7012603](https://github.com/OrzGeeker/OrzMusic/commit/7012603))

### 其他

- docs(android): 记录解码器打包决策与流式播放方案 ([de8eee4](https://github.com/OrzGeeker/OrzMusic/commit/de8eee4))
## [0.7.1](https://github.com/OrzGeeker/OrzMusic/compare/android-v0.7.0...android-v0.7.1) - 2026-11-20

### 新增

- feat(android): store-check 支持检查已发布产物;补 0.7.0 真机与上游阻塞记录 (#26) ([8b0539e](https://github.com/OrzGeeker/OrzMusic/commit/8b0539e))

### 其他

- ci(android): 发版改走 EasyRelease 的 android-v0.1.0 (#29) ([536769e](https://github.com/OrzGeeker/OrzMusic/commit/536769e))
- docs(android): 补 TCL 电视的 0.7.0 验收记录 (#28) ([9ea7514](https://github.com/OrzGeeker/OrzMusic/commit/9ea7514))
- docs(backlog): 评估 Web 与 Vapor 的拆分,结论是暂不做目录拆分 (#27) ([f154585](https://github.com/OrzGeeker/OrzMusic/commit/f154585))
## [0.7.0] - 2026-11-20

### 新增

- feat(android): 引入 Android 客户端(clients/android) (#21) ([917f3fd](https://github.com/OrzGeeker/OrzMusic/commit/917f3fd))

### 修复

- fix(android): 发版脚本生成的 CHANGELOG 只有标题没有条目 (#23) ([92a993d](https://github.com/OrzGeeker/OrzMusic/commit/92a993d))
- fix(android): 发版脚本适配受保护的 main —— 改成「准备分支 → PR → 打 tag」两步 (#22) ([9e3528e](https://github.com/OrzGeeker/OrzMusic/commit/9e3528e))
