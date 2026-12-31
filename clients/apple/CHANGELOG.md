# 更新日志 · OrzMusic Apple 客户端

Apple 客户端版本独立于服务端和 Android。版本唯一来源是
[`version.properties`](version.properties)，发版入口是
`bash scripts/apple-release.sh`。

## [0.7.1] - 2026-12-31

- 修复侧栏宽度压缩时 OrzMusic 字标逐字换行、底部按钮溢出的布局问题。

## [0.7.0] - 2026-12-31

- 修复 macOS 默认输入为虚拟/aggregate 设备时原生格式无法播放（AVAudioEngine -10875）。
- 补齐 macOS App Store `.pkg` 打包与上传链路。
- 修复 macOS 正在播放/队列/设置页布局与键盘焦点样式问题。

## [0.6.0] - 2026-12-30

- Apple 客户端 0.6.0。

## [0.5.3] - 2026-12-03

### 修复

- **OGG 播放中快速切歌必崩**（#113）：`NativePCMPlayer.handleSpectrumTap` 把
  `AVAudioPCMBuffer.floatChannelData` 的指针带进了异步队列，而 buffer 内存只在
  tap 回调期间有效 —— 切歌后立刻复用，队列里再读就是 use-after-free
  （真机栈：`EXC_BAD_ACCESS` + PAC failure，线程 `cn.jokerhub.orzmusic.spectrum`）。
  现在回调线程内先拷贝样本再交给 FFT 队列；同时把 `MTAudioProcessingTap` 的
  `clientInfo` 从 `passUnretained` 改为 `passRetained` + `finalize` 释放。

### 性能

- **预热下一首的解码器**（`PCMStreamWarmup`）：首播的固定成本是解码器 open，不是下载。
  预热时直接 `PCMStream.open` 并把句柄留给下一次切歌 `take()` 接管。
  压测 44 次切换：median 51ms → **34ms**、avg 71ms → **56ms**。
- **同一首原始文件不再被下载两次**（`RawDownloadCoordinator`）：预热和真正播放会同时
  要同一个 raw 文件，以前各发一次请求（TV 上实测同一首 `it` 被下两次、各 ~500ms）。
- **预热深度 1 → 2**：模块文件几十 KB，多拉一首的代价远小于切歌等待。
- **子歌目录缓存**（`SubsongCatalog`）：读子歌要另开一个解码器，现在按
  「路径 + 大小 + mtime」缓存，同一首反复切不再重复付 open 成本。

### 新增

- **快速切歌压测门禁**（`scripts/test-ios-stress.sh`，已接入 `apple.yml`）：
  遍历 22 个格式各播 250ms 就切走，断言进程不崩。默认用 `keygenmusic/` 子模块的
  真实曲目起一个本地假后端（`scripts/stub-api.py`），不依赖生产网络。
  自动化钩子：`-OrzStressSwitch` / `-OrzStressSwitchRounds N`。

## [Unreleased]

### 修复

- **macOS 原生格式无法播放（AVAudioEngine -10875）**：默认输入设备是 aggregate /
  虚拟输入（如 Omi Recorder）时，macOS 27 的 `AVAudioEngine` 会把输出 AUHAL 切到
  输入设备，`outputNode` 硬件格式变成 0ch/0Hz，`engine.start()` 报
  `com.apple.coreaudio.avfaudio error -10875`（XM/MOD/IT 等模块格式全部失败）。
  现在启动/恢复前显式把输出节点绑定到系统默认输出设备。
- **macOS「正在播放」详情页右侧被裁切**：宽屏双栏原来固定封面 420 + 间距 44 + 控制区 440
  加内边距，超过 macOS sheet 最小宽度 760，标题/进度条/音量条右侧直接出界。
  现在按实际 sheet 尺寸计算封面/间距/内边距（560→420 自适应），sheet 最小宽度提到 860，
  右列吃掉剩余宽度；并验证 860×620 下完整显示。
- **macOS 播放队列 sheet 被压成只有 header 的一条窄窗**：QueueView 补 macOS 最小尺寸
  540×520，队列列表与已保存歌单正常显示。
- **macOS 设置页重复显示服务器 URL**：Form 把 `TextField` 的首参数当标签，导致同一 URL
  出现两次；改为 `LabeledContent("服务器地址")` + 隐藏标签的输入框。测试连接按钮改为
  与品牌一致的深色次级胶囊按钮，sheet 最小宽度 560。
- **主界面刷新按钮冗余**：宽屏侧栏展开时侧栏底部已有刷新入口，顶栏不再重复显示；
  仅侧栏收起时才在顶栏补一个。
- **按钮高亮边框**：这些绿色方框是 macOS 键盘导航的 system focus effect（首次打开
  sheet 会自动聚焦首个按钮）；自定义圆形/胶囊按钮上的系统方框高亮已用
  `.focusEffectDisabled()` 关闭（关闭/保存/更多/编辑、刷新、侧栏切换、播放控制）。
- **「正在播放」关闭按钮位置**：从右侧控制列顶部移到 sheet 固定右上角（与设置/队列一致）。
- **左侧边栏重复的切换按钮**：`.toolbar(removing: .sidebarToggle)` 去掉 macOS
  NavigationSplitView 自动添加的顶部圆形侧栏按钮，只保留品牌行/顶栏里自己的那个。

### 变更
- （下一批改动）


## [0.5.2] - 2026-12-03

这一版把「列表行」这件事彻底收口：状态怎么显示、点一下会发生什么、滑到底会不会续页，
三端（Apple / Android / Web）完全一致。口径见仓库 `Docs/row-states.md`。

### 修复

- **选中组内格式后再点所属分组，列表不动**：`BrowseFilter.selectGroup` 以前只在跨组时
  清格式，于是「组内某格式 → 点该组」查询没变、列表不刷新。现在**点分组就是看整组**
  （永远清掉具体格式）；侧栏取消判定改成"只有已选中整组时再点才取消"。
- **左缘右滑拉抽屉会顺带播放**：手势原先用 `simultaneousGesture` 挂在内容上，触摸同时
  传给列表行，松手被当成点击。现在只覆盖**左缘 18pt** 的透明区域并独占手势。

### 变更

- **播放指示重做（状态槽）**：以前把跳动条叠在封面的 O 形标上，两个图形糊在一起；
  现在状态槽只渲染一种内容 —— 非当前行是封面，当前行是 **5 根柱**（播放中跳动、
  暂停时静止成高低错落的一排），与 Android `PlayBars`、Web `.row-play-state` 同一套参数。
- **点当前行 = 播放/暂停切换**（`playOrToggle`），与 Android/Web 一致。
- **列表滑到底自动加载**：距底 240pt 时自动 `loadMore`（Web 同阈值），底部按钮保留兜底。
- **播放坞进度条变细**：8pt 整块矩形 → 2.5pt 胶囊，触摸区域仍是 10pt。
- **设置页字体统一**：正文 13pt、分组标题 10pt 大写 + 字距、脚注 11pt muted。
- **去掉顶栏重复的队列入口**：只保留播放坞里那个。

## [0.5.1] - 2026-12-03

这一版是 0.5.0 之后的收口：分组筛选修好、小屏导航统一、响应式口径与另两端对齐，
再加上分发必需的隐私清单与出口合规声明。

### 新增

- **应用图标**：`Resources/AppIcon/` 由 `scripts/make-icon.swift` 生成（8 个 iOS 尺寸 +
  macOS `AppIcon.icns`，满幅近黑底 + 暖白环 + 薄荷五柱，无透明无圆角），`bundle.sh`
  拷贝并声明 `CFBundleIcons` / `CFBundleIcons~ipad`；`scripts/test.sh` 加了完整性断言。

### 修复

- **点分类筛选没反应**：侧栏的分组标题以前只是 `Text`（不是按钮），窄屏的
  分类 chip 虽然能点，但 `selectGroup` 只改状态、**没有触发请求**，所以点格式列表会变、
  点分类纹丝不动。现在分组标题本身就是筛选项，`selectGroup` 与 `selectFormat` 走同一条
  加载路径；筛选规则抽成 `OrzMusicCore/BrowseFilter`（格式与分组二选一、格式优先），
  并新增 9 个用例锁住语义。服务端同步支持 `?group=`（见仓库根 CHANGELOG）。
- **封面圆角不一致**：`CoverArt` 与正在播放的大封面把 `RadialGradient` 放在
  `overlay` 里，overlay 不继承圆角形状 —— 光晕中心落在角上时那个角会被涂成直角方块
  （列表条目、播放坞、详情页大封面都中招）。现在光晕先 `clipShape` 成同一个
  `RoundedRectangle(.continuous)` 再叠描边，四个角一致。
- **分组计数比列表少 63 首**：客户端 `extraGroups` 把 AHX 归到「芯片与合成」，而服务端按
  manifest 算进「复古主机」——侧栏显示 229 首、列表却是 292 首。现在 `/api/songs/formats`
  每个格式都带 `group`（与 `?group=` 用同一张表），客户端优先用它、老服务端才回退本地清单。
- **iPad 顶部空白**：`NavigationSplitView` 从 `GeometryReader` 里移出（那里在 iPad 上
  还会渲染成空窗口），宽度改用 `onGeometryChange`；隐藏系统导航栏，侧栏折叠/展开
  由自己的按钮控制，内容直接从屏幕顶部开始。
- **iPhone 正在播放页**：关闭按钮由圆角方形改圆形；整页可滚动，小屏（SE）音量行
  不再被裁；四个传输按钮改成显式圆形背景（`glassEffect(in: .circle)` 贴边会把
  最外侧圆压出直角）。

### 变更

- **分类抽屉支持左缘右滑打开**：汉堡按钮在顶栏左侧，单手握持时够不到；现在从屏幕左缘
  向右滑就能拉出侧栏（起点 28pt 内、横向 > 40pt、纵向抖动 < 90pt 才触发，
  避免和列表滚动/点击打架）。顶栏按钮保留 —— 手势做不了 VoiceOver/Switch Control，
  首启也需要可见入口。判定抽成 `OrzMusicCore/DrawerGesture`，7 个用例覆盖。
- **响应式阈值与 Web/Android 对齐**：外壳 840、播放坞单行 840、列降级 1000、
  正在播放双栏 760（口径见仓库 `Docs/responsive.md`）；专辑/大小列在 <1000pt 时隐藏。
- **窄屏播放坞补齐上一首/下一首与时长**：以前窄屏只有「播放 + 队列」，而 Web 与
  Android 的窄屏都有上一首/下一首和时长 —— 小屏反而少了两条最常用的操作。
  现在窄屏是「封面 + 标题/艺术家/时间 + 上一首/播放/下一首 + 队列」，三段式不变。
- **小屏改成抽屉式分类侧栏**：iPhone 上不再用「一行分组 chip + 一行格式菜单」，
  而是点顶栏汉堡从左侧滑出与 iPad 相同的 `FormatSidebar`（点遮罩 / 左滑 / 选中任一项
  都会收起）。顶栏因此只剩一行，列表多拿到约一行高度和整行宽度；设置与刷新移到抽屉
  底部，和宽屏侧栏同一位置。验收钩子加了 `-OrzSelectGroup <id>` 与 `-OrzOpenSidebar`。
- 声场改成「绝对电平（-58…-6 dB）+ 瞬态增强」：快起 0.20 / 慢落 0.72、低频鼓点给
  中高频轻微托举，柱子不再是一堵平墙；每柱 AGC 相对归一化会让稳态段落全被拉满，
  已放弃。

### 上架基础件

- `Resources/PrivacyInfo.xcprivacy`：无跟踪、无收集；唯一 required-reason API 是
  UserDefaults（`CA92.1`）。`bundle.sh` 拷进 bundle 根（iOS）/ `Contents/Resources`（macOS）。
- `Info.plist`：`ITSAppUsesNonExemptEncryption=false`、`CFBundleDisplayName`、
  `NSHumanReadableCopyright`，macOS 另加 `LSApplicationCategoryType`。
- `scripts/test.sh` 加了断言（plist 合法、含 UserDefaults 声明、键齐全、确实拷贝）。

## [Unreleased]

### 修复

- **OGG 播放中快速切歌必崩**（`SIGSEGV` + pointer authentication failure）：
  `NativePCMPlayer.handleSpectrumTap` 把 `AVAudioPCMBuffer.floatChannelData` 的指针
  带进了异步队列 —— buffer 内存只在 tap 回调期间有效，切歌后立刻复用，队列里再读
  就是 use-after-free。现在**在回调线程内**把样本拷成自己拥有的数组，FFT 仍在串行
  队列里跑。顺带把 AVPlayer 侧 `MTAudioProcessingTap` 的 `clientInfo` 从
  `passUnretained` 改为 `passRetained` + `finalize` 释放，避免同一类悬垂。
- **选中组内格式后再点所属分组，列表不动**：`BrowseFilter.selectGroup` 以前只在
  "跨组"时清格式，于是「组内某格式 → 点该组」查询没变、列表不刷新。现在**点分组
  就是看整组**（永远清掉具体格式），侧栏的取消判定也改成"只有已选中整组时再点才取消"。
- **左缘右滑拉抽屉会顺带播放**：手势原先用 `simultaneousGesture` 挂在内容上，触摸
  同时传给了列表行，松手被当成点击。现在只覆盖**左缘 18pt** 的一条透明区域并独占
  手势，列表其余部分行为不变。

### 新增

- **快速切歌压测门禁**：`scripts/test-ios-stress.sh` 遍历 23 个格式各取一首，
  每首只播 250ms 就切走，3 轮 ≈ 66 次切换；断言进程不崩且打印完成标记。
  已接入 `apple.yml`（改动 `clients/apple/**` 即跑）。新增自动化参数
  `-OrzStressSwitch` / `-OrzStressSwitchRounds N`，方便本地复现。

### 变更

- **播放坞进度条变细**：8pt 整块矩形 → 2.5pt 胶囊（触摸区域仍是 10pt），观感不再像粗横杠。
- **设置页字体统一**：正文 13pt（原 `Form` 默认 17pt），分组标题改成 10pt 大写 + 字距，
  脚注 11pt muted —— 与曲库列表、播放坞同一套字号。
- **去掉顶栏重复的队列入口**：队列只保留播放坞里那个（常驻、离拇指近），
  顶栏不再放「队列 N」。
- **播放指示重做（状态槽）**：以前把跳动条**叠**在封面的 O 形标上，两个图形糊在一起。
  现在状态槽只渲染一种内容 —— 非当前行是封面，当前行是 5 根柱（播放中跳动、
  暂停时静止成高低错落的一排）。尺寸/动画与 Web、Android 统一，口径见
  `Docs/row-states.md`。
- **点当前行 = 播放/暂停切换**：`playOrToggle`，与 Web `rowAction`、Android 同名方法一致。
- **列表滑到底自动加载**：`onScrollGeometryChange` 距底 < 240pt 时自动 `loadMore`，
  与 Web 的 240px 阈值一致；底部「加载更多」按钮保留作兜底。

## [0.5.0] - 2026-12-02

### 新增

- **全息声场**：播放坞上方可折叠面板（`全息声场 · PCM 实时`）+ 正在播放封面下方的镜像柱状条，
  48 根对数分组柱（40 Hz…16 kHz），配色薄荷→青→紫→琥珀，与 Web / Android 对齐。
  原生格式在 `AVAudioEngine` 主混音上装 tap；AVPlayer 走 `MTAudioProcessingTap`，
  同一份 `SpectrumAnalyzer`（1024 点 FFT、快起慢落）。设置里可关闭，关闭后不装 tap。
- iPhone 列表空间：顶栏压成「品牌 + 当前筛选 + 队列/设置/刷新」一行，搜索行随滚动收起，
  23 个格式收进「格式」菜单（保留勾选与曲目数），列表可用高度从约一半提升到七成以上。

### 修复

- `NativePCMPlayer` 用交织 Float32 连 `AVAudioEngine`，`connect(_:to:format:)` 会抛
  ObjC 异常直接 abort（原生格式一点播放就闪退）。改为非交织格式 + 回调里反交织，
  顺手删掉实时回调中的临时分配。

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
