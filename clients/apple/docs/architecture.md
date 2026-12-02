# OrzMusic · Apple 客户端架构

> **状态:当前阶段已在本机实测**（2026-11-24）：37 例 Swift Testing + 1 个手动 conformance、iOS/macOS 构建、
> iOS 模拟器、OCR、品牌深色界面、队列/设置、AVPlayer 远程播放与原生流式解码。
> 模块格式的原生解码**已接入** OrzAudioCore v1.6.0 apple-full（ABI 1.1，23 格式，D25）。

这一篇记录 `clients/apple` 的边界、与 `clients/android/` 的对齐方式、验证记录和路线图。
目标仓库是 [`OrzGeeker/OrzMusic`](https://github.com/OrzGeeker/OrzMusic)。

## 1. 定位与边界

- `clients/apple` 是 OrzMusic 的 Apple 客户端子工程；构建、测试和发版脚本在本目录内自洽。
- 上游 `clients/README.md` 已为 Apple 端预留目录与包名
  `com.jokerhub.orzmusic.apple`；本工程用 `bundle.properties` 覆盖仓库默认的
  `com.easyapple.*`（见 §5）。
- **客户端不复制服务端口径**。以下内容只链接，不在本仓库维护第二份：
  - HTTP API / 分页 / 错误：根目录 `Docs/api.md`（机器可读：`GET /api/openapi.json`）
  - 播放策略、格式清单、缓存：根目录 `Docs/format-support.md`
  - 解码 SDK 版本与校验：根目录 `audio-core-sdk.lock.json`
  - 品牌母版：根目录 `Resources/Public/brand/orz-logo.svg`

## 2. 分层：与 Android 一一对应

```
OrzMusicCore（library，不 import SwiftUI / AVFoundation / URLSession）
  · Models（DTO）
  · OrzMusicTransport（HTTP 契约）
  · PlaybackQueue
  · PlaybackPolicy + PlaybackRoute
  · DecoderManifest / DecoderManifestSource
  · FormatCatalog / UrlResolver / CacheKey
        ↓
OrzMusic（SwiftUI + URLSession + AVPlayer）
  · AppModel（状态编排）
  · URLSessionTransport（Retrofit 的对应物）
  · AVPlayerAudioPlayer（ExoPlayer 的对应物）
  · RuntimeDecoderManifest（运行时能力探测）
```

| Android | Apple | 说明 |
|---|---|---|
| `core/model/Models.kt` | `OrzMusicCore/Models.swift` | 字段、默认值、格式化口径一致 |
| `core/api/OrzMusicTransport.kt` | `Transport.swift` | 同样的方法与分页参数（`page` / `per`） |
| `core/playback/PlaybackQueue.kt` | `PlaybackQueue.swift` | Swift 用值类型；行为逐条对齐 |
| `core/playback/PlaybackPolicy.kt` | `PlaybackPolicy.swift` | 策略选择在客户端核心，不在解码 SDK |
| `core/playback/DecoderManifest.kt` | `DecoderManifest.swift` | 同一份 `decoder-profile.json` 格式集合 |
| `audio-kit` + `OrzAudioCore` | `OrzMusicNative` + 1.6.0 apple-full | C ABI 封装 + 流式 PCM（AVAudioEngine） |
| `data/OrzMusicApi.kt`（Retrofit） | `URLSessionTransport.swift` | 只做 HTTP + JSON |
| `player/PlaybackController`（Media3） | `AVPlayerAudioPlayer.swift` | 只做播放/seek/报错，不拥有队列 |
| Compose `AppRoot` / `AppViewModel` | `RootView` / `AppModel` | 视觉与交互按 iOS 习惯重做，不逐像素搬 |

### 2.1 三种播放策略（native-first）

`PlaybackPolicy.route(song:transport:manifest:)` 与 Android 同语义：

| 后端 `playStrategy` | 本机有 decoder | 路由 |
|---|---|---|
| `directFile` | 无关 | `.remote(/stream)` |
| `serverDecode` | 否 | `.remote(/stream)`（服务端转 PCM WAV） |
| `serverDecode` | 是 | `.native(/raw)`（本机解码） |
| `wasmDecode` | 是 | `.native(/raw)` |
| `wasmDecode` | 否 | `.unsupported(格式)`（引导网页播放器） |

Apple 端 `RuntimeDecoderManifest` 现在直接读 `orz_get_format_count()` /
`orz_get_format_info()`，报告 v1.6.0 full 的 23 个格式；`PlaybackPolicy` 与 UI
不需要知道具体 decoder。清单仍是编译期描述，运行时才是「这台设备能解什么」。

### 2.2 队列语义

与 Android / Web 同一条线：`setFrom`（目标不在列表就追加）、`next` / `previous`
（越界返回 `nil`）、`remove`（删当前项时索引落到下一首或末尾）、
`activeList(fallback)`（队列为空回落当前列表）。这些行为有 9 个一致性单测（含队列重排），
Android 侧对应 `PlaybackQueueTest.kt`。

## 3. 界面：Apple 原生 + OrzMusic 品牌

最低系统 **iOS 26 / macOS 26**。设计目标不是“再做一个 Apple Music”，而是让 Apple 端
和 Web 播放器 / Android 客户端看起来是同一个 OrzMusic，同时保留 iOS/macOS 的导航与
控件习惯。设计依据是 Apple HIG 的 Color / Dark Mode / Materials / Accessibility /
Designing for iOS 与 Adopting Liquid Glass，核验日期 2026-11-23。

### 3.1 品牌外观（D24）

**固定深色品牌外观**，不跟随系统亮色 —— 与 Web/Android 的暗色播放器一致。依据是
品牌一致性，不是“暗色更酷”；因此所有文本/控件都按深色背景重新验证对比度。

| 角色 | 值 | 用途 |
|---|---|---|
| canvas | `#0B0D0C` | 页面背景 |
| panel / panel-2 | `#101311` / `#151917` | 列表行、输入框、封面 |
| line | `#242A26` | 分隔线、控件描边 |
| text | `#F4F2EA` | 主文字 |
| muted / dim | `#89918B` / `#626A65` | 次要文字、表头 |
| accent | `#39E58C` | 选中、播放、链接、光晕 |
| modules / retro / synth / standard | `#8BE9FD` / `#FBBF24` / `#39E58C` / `#A1A1AA` | 格式识别 |

- 品牌色只做强调与小面积识别；不做大面积渐变底色。
- 封面是「近黑面板 + 品牌圆环五柱 + 格式色微光」，对应 Web `.track-art`。
- 文字使用系统字体 + Dynamic Type；数字用 tabular/monospaced。

### 3.2 信息架构

| 平台 | 布局 |
|---|---|
| iPhone（<840pt，见 [响应式口径](../../../Docs/responsive.md)） | 顶栏（汉堡 + 品牌 + 当前筛选 + 队列）+ 列表 + 底部播放坞；**分类走左侧抽屉**（同一个 `FormatSidebar`） |
| iPad / Mac（≥840pt） | `NavigationSplitView`：左侧格式侧栏 + 右侧顶栏/六列表格/播放坞 |
| 曲库 | 品牌顶栏 + `音乐资料库` eyebrow + 当前筛选标题 + 搜索 + 队列计数 + 刷新 |
| 队列 / 设置 | 品牌顶栏 + eyebrow + 标题，原生 `List` / `Form`，sheet 呈现 |
| 正在播放 | sheet（大 detent），品牌黑背景；宽屏双栏、窄屏单栏 |

- **格式导航**：窄屏是**从左侧滑出的抽屉**，宽屏是常驻侧栏，两者是同一个
  `FormatSidebar`（2026-12-02 改：之前小屏是「一行分组 chip + 一行格式菜单」，
  垂直方向吃掉约 44pt、横向被 chips 挤占，而且和大屏不是同一套信息架构）。
  分组标题本身就是筛选项，行高 34pt 保证可点。
- **分类筛选**：点分组 → `GET /api/songs?group=retro`（服务端把分组展开成格式集合）；
  点格式 → `?format=xm`。规则集中在 `OrzMusicCore/BrowseFilter`：**格式与分组二选一、
  格式优先**，选中格式后分组只用于收窄格式菜单、不会再发给服务端。
- **搜索**在曲库顶栏，结果复用同一套表格行与空状态。
- **宽屏表格**：标题 / 艺术家 / 专辑 / 大小 / 格式 / 时长；窄屏收成两行。
- **队列 / 设置**：sheet 内的品牌头部 + 原生 List/Form；队列 `.onMove` / `.onDelete` /
  滑动删除、保存当前队列、加载/删除歌单。
- **设置**：`Form` + `LabeledContent` + `TextField` / `Link`，服务器测试与解码能力说明。

### 3.3 组件与 Liquid Glass

- 筛选 chip：选中态薄荷 tint + 半透明底，未选中是 `panel-2` + 描边；
  格式色只出现在圆点/徽标。
- 播放态：三根柱（`TimelineView` 驱动）替代 SF Symbol，与 Web `playing-bars` 一致；
  Reduce Motion 时静止。
- Liquid Glass 用在“浮在内容上”的控件：顶栏、侧栏、底部播放坞、正在播放的次级按钮；
  列表、表单、chip 用不透明品牌面板，避免所有表面都变成玻璃导致层级消失。
- 正在播放的主播放键是「黑底 + 薄荷描边 + 外发光」，对应 Web `.main-play`。
- 空/错误状态走 `ContentUnavailableView`；错误行内可重试。

### 3.4 与 Web / Android 的对应

| Web / Android | Apple |
|---|---|
| 侧栏 `.format-group` / `FormatCatalog` | 两行格式 chip（分组 + 具体格式） |
| `.topbar`：音乐资料库 + 当前筛选 + 搜索 + 队列 | 曲库品牌顶栏 |
| `.song-table` 七列 | 宽屏六列（标题/艺术家/专辑/大小/格式/时长） |
| `.player-dock` | 底部播放坞（宽屏三段 / 窄屏一行） |
| `.queue-panel` | 队列 sheet（原生 List） |
| `.main-play` 黑底薄荷描边 | 正在播放主按钮 |
| 深色品牌色板 `--bg/--accent/...` | `OrzTheme` 同名语义令牌（D24） |

## 4. 实测记录（2026-11-23，iPhone 18 Pro / iPad Pro 13" / iOS 27.2）

| 项 | 命令 | 结果 |
|---|---|---|
| 宿主机构建 | `xcrun swift build` | ✅ macOS + iOS Simulator |
| 单测 | `xcrun swift test` | ✅ 37 例 / 7 suites（Core 34 + Native 3）+ 1 conformance 默认跳过 |
| iOS 运行时单测 | `scripts/test-ios.sh OrzMusic` | ✅ 37 通过 / 0 失败 |
| 跨端 conformance | `scripts/conformance.sh` | ✅ macOS arm64：22/22 fixture 通过（thx skipped；SID 0.001 容差；MO3 seek 标记差异） |
| iOS 打包 | `scripts/bundle.sh --app OrzMusic --platform iOSSimulator` | ✅ `CFBundleIdentifier = com.jokerhub.orzmusic.apple` |
| 模拟器启动 | `scripts/run-sim.sh --app OrzMusic` | ✅ 进程稳定，曲库 5533 首 |
| OCR 断言 | `https://github.com/EasyIndie/EasyApple/blob/main/tools/ui-assert.sh` | ✅ `Orz` / `Tracks` / `CHIP` |
| iPad 宽屏 | `run-sim --device "iPad Pro 13-inch"` | ✅ 左侧格式栏 + 六列表格 + 播放坞 |
| 播放坞 / 正在播放 | `-OrzAutoPlayFormat mp3 [-OrzOpenNowPlaying]` | ✅ mp3 实际播放、进度推进、品牌界面 |
| 队列 / 设置 | `-OrzOpenTab queue` / `-OrzOpenTab settings` | ✅ 品牌头部 + 原生 List/Form |
| `directFile` 播放 | AVPlayer 直连 `/stream`（mp3） | ✅ `timeControlStatus=playing`、进度递增 |
| 原生 MOD（流式） | `-OrzAutoPlayFormat mod` | ✅ raw 15,630 B；首块后立即播放，进度递增 |
| 原生 SC68（流式） | `-OrzAutoPlayFormat sc68` | ✅ raw 16,758 B；44.1kHz / 180s 流式播放；无 seek 能力 |
| 原生 seek/pause 压测 | `-OrzAutoPlayFormat mod -OrzStressSeek` | ✅ 12 seeks / 6 underruns / ring 峰值 95,744 帧 |
| macOS 原生 MOD | 直接运行 `.app` + `-OrzAutoPlayFormat mod` | ✅ 流式播放，进度 0:13/1:16 |
| iPhone SE3 真机 | `scripts/run-device.sh ... --launch-arg -OrzAutoPlayFormat --launch-arg mod` | ✅ 已安装/启动；小屏 UI + 原生 MOD 流式 |
| iPad Pro 12.9" 真机 | 同上，iPad UDID；宽屏 | ✅ 侧栏/六列表格；原生 MOD 0:13/1:16 |
| 运行时能力 | `orz_get_format_count()` | ✅ 23 格式（full） |
| 窄屏列表高度 | iPhone 18 Pro 模拟器截图 | ✅ 顶栏一行 + 搜索行（可收起），分类进抽屉，列表约七成半屏高 |
| 分类筛选 | `-OrzSelectGroup retro` + 桩服务器请求日志 | ✅ 发 `GET /api/songs?group=retro`，列表只剩 NSF/SAP/SC68/SID/SPC/YM/AHX/THX，标题与计数同步 |
| 窄屏分类抽屉 | `-OrzOpenSidebar` 截图 | ✅ 品牌在状态栏下方、分组标题可点、选中组高亮、底部状态/队列/设置/刷新 |
| 声场（原生） | `-OrzAutoPlayFormat mod -OrzOpenNowPlaying` | ✅ `AVAudioEngine` tap：48 柱随 MOD 内容变化，暂停后慢回落 |
| 声场（AVPlayer） | `-OrzAutoPlayFormat mp3 -OrzOpenNowPlaying` | ✅ `MTAudioProcessingTap`：mp3 直连也出声场（audioMix 播后补挂生效） |

`simctl` 不能注入触摸，所以 UI 验收用两个启动参数（见 app README）：
`-OrzAutoPlayFormat <format>` 先筛选再播第一条，`-OrzOpenNowPlaying` 直接打开正在播放，
`-OrzOpenTab library|queue|settings` 直接切 tab；`-OrzStressSeek` 对当前原生流做 12 次
seek/pause 并输出诊断；`-OrzSelectGroup retro` 按分类筛选、`-OrzOpenSidebar` 启动即展开
分类抽屉（用来截图验收小屏侧栏）。这只影响验收路径，不改变正常启动。

> ⚠️ 验收跑完必须收尾。`-OrzAutoPlayFormat` 起播后**不会自己停**，而模拟器的音频输出
> 走的是 Mac 扬声器 —— 2026-12-02 就出现过「Mac 后台一直有音乐，找不到来源」，实际是
> 一个忘了关的模拟器实例（`OrzMusic -OrzAutoPlayFormat xm`）。每次截图/验收结束后执行：
>
> ```bash
> xcrun simctl terminate <udid> com.jokerhub.orzmusic.apple
> xcrun simctl shutdown all            # 或按需保留，但至少关掉正在播的那个
> ```
>
> 真机上则是另一回事：App 带 `UIBackgroundModes: audio`，锁屏/切后台会继续播，
> 验收完从多任务里划掉即可。

### 4.1 真机矩阵（2026-11-24 核验）

| 设备 | 型号 / UDID | 系统 | 用途 |
|---|---|---|---|
| iPhone SE (3rd generation) | iPhone14,6 / `<iPhone-SE-UDID>` | iOS 27.2 | 4.7" 小屏、Touch ID、紧凑布局、锁屏/线控 |
| iPad Pro 12.9-inch (4th generation) | iPad8,11 / `<iPad-UDID>` | iPadOS 27.2.1 | 1024pt 宽：宽屏侧栏 + 六列表格；锁屏/音频 |
| MacBook Air | MacBookAir10,1 / `<Mac-UDID>` | macOS 27.2.1 | macOS 窗口/音频 |

三台都满足部署目标 iOS/macOS 26。**真机链路已打通**：用 Xcode Automatic Signing
生成了 wildcard `iOS Team Provisioning Profile: *`（Team `2N62934Y28`，已包含两个
UDID；profile 只在 `~/Library/MobileDevice/Provisioning Profiles/`，不入库），
`scripts/run-device.sh` 会按目标 UDID 自动挑 profile，调用 `bundle.sh --platform iOSDevice`
签名，再用 `devicectl` 安装/启动/截图。

实测：

```bash
scripts/run-device.sh --app OrzMusic --udid <iPhone-SE-UDID> \
  --launch-arg -OrzAutoPlayFormat --launch-arg mod --screenshot /tmp/orz-se.png
scripts/run-device.sh --app OrzMusic --udid <iPad-UDID> \
  --launch-arg -OrzAutoPlayFormat --launch-arg mod --screenshot /tmp/orz-ipad.png
```

- iPhone SE3：已安装/启动，375×667 小屏紧凑壳，原生 MOD 流式播放；
- iPad Pro 12.9"：已安装/启动，宽屏侧栏/六列表格，原生 MOD 进度 0:13/1:16；
- 锁屏 / 控制中心 / 耳机线控 / CarPlay 仍需人工在设备上点验。

### 4.2 测试框架

所有用例已从 XCTest 迁到 **Swift Testing**：

- `import Testing`，`struct` suite，`@Test`，`#expect` / `try #require`；
- 参数化留作后续（格式分组、尺寸格式化等重复断言可以先保持可读的单条 `#expect`）；
- 测试全部位于 `clients/apple/Tests/`，使用 Swift Testing；
- `scripts/test-ios.sh` 读 `xcresult` 汇总，不依赖 XCTest 的输出格式。

## 5. Bundle ID 与版本

固定包名在 `bundle.properties`：

```properties
bundle_id=com.jokerhub.orzmusic.apple
```

版本唯一来源是 `clients/apple/version.properties`，与根 `VERSION`（server）和
`clients/android/version.properties` 分开。`CFBundleShortVersionString` / `CFBundleVersion`
由 `scripts/bundle.sh` 注入；tag 使用 `apple-vX.Y.Z`。

## 6. 已知限制

- 首次播放模块/芯片格式要先下载 raw（几十 KB）并等首块解码；ring buffer 约 2 秒。
- 长曲目 / 真机上的 underrun、seek、后台切换、耳机切换仍需压测。
- raw 文件缓存保留；不再写整曲 WAV，旧版本 `PCM/*.wav` 可手动清理。
- 锁屏 / 控制中心 / 耳机线控的 `MediaSessionController` 已接，但没有真机锁屏验收；
  CarPlay 未接。
- full profile 是 GPL-3.0-or-later；App Store 分发前必须先解决 GPLv3 合规问题。
- 艺术家页 / 专辑页 / 定位当前曲目未做（后端专辑当前为空）。
- tvOS / 遥控器形态、键盘快捷键未做。
- 歌单没有改名和逐首排序。
- 没有 App 图标与商店物料；真机签名链路已打通（wildcard profile 不入库），发布链路沿用 [05](05-app-conventions.md) §5。

## 7. 原生解码与下一阶段

### 7.1 已接入（D25 / D26）

v1.6.0 的 `apple-full` XCFramework 提供 iOS device / simulator / macOS `arm64_x86_64` 通用 slice，
`orz_get_format_count()` 在运行时报告 **23** 个格式，与 Android/Web/Server 的 full profile 一致。

- 消费方式：`Package.swift` 的 `binaryTarget` 锁定 v1.6.0 + SHA-256
  `d80343d5e496b54f8a7e643cd69fe25abbd247179a07e3bb53ba3453e1994fce`。
- 平台适配：`OrzMusicNative` 封装 C ABI（create/render/seek/cancel/destroy）。
- 播放：`NativePCMPlayer` 后台 2048 frames/chunk 解码 → 约 2 秒 ring buffer →
  `AVAudioSourceNode` / `AVAudioEngine`；不再写整曲 WAV。
- raw 文件缓存在 `Caches/OrzMusic/raw/<sha256|id>/<fingerprint>.<format>`：身份是
  CAS 内容哈希（老服务端回退 `id`），带 `orz_build_info()` fingerprint，解码器升级后
  旧文件自动失效；旧的 `<id>.<format>` 键不再读取，可手动清理。
- seek：仅当 `ORZ_CAP_SEEK` 存在时清空 ring + 解码器 seek；SC68/NSF 等禁用 UI 定位，不会误触发 fallback。
- 暂停：先静音，暂停持续 1.5s 后从后台线程 `engine.pause()`，期间位置/ring 保留；
  快速「点一下就继续」仍走原来的静音路径，不会重建引擎。
- EOS：`releaseEngine(keepPosition: true)` 停掉音频线程并 `AVAudioSession.setActive(false)`，
  位置/时长保留给 UI；整曲结束后不再空转 engine。
- 播放器骨架：`NativePCMPlayer` 改为官方 `OrzAudioCoreStream.PCMStream`（解码线程 +
  有界 ring + 入队式 seek/subsong），本端只留 `AVAudioSourceNode` sink、音量、
  `AVAudioSession` 与 `OrzAudioPlayer` 契约；`Sources/OrzAudioCoreStream` 由
  `scripts/update-orz-audio-core-stream.sh` 从锁定的 SDK 制品同步，CI 用 `--check` 防漂移。
- 定位：进度条判据从 `ORZ_CAP_SEEK` 改为 `supportsNativeSeek || supportsFastForwardSeek`，
  BP/NSF/YM 现在可拖动；SID/V2M/MIDI/AHX/AdPlug 仍不开放（manifest `fastForwardSeek:false`）。
- 子歌：`OrzNativeDecoder.subsongs()` 读 `orz_get_subsong_info()`，正在播放页在多曲文件
  （NSF/SID/SC68/D00…）显示子歌菜单，切换走 `PCMStream.selectSubsong`。
- 声场：`SpectrumAnalyzer`（OrzMusicNative）是唯一的 FFT 实现，48 根对数分组柱、快起慢落；
  原生格式从 `AVAudioEngine.mainMixerNode` 的 tap 取 PCM，AVPlayer 用
  `MTAudioProcessingTap`（audioMix 晚到也能生效，失败就静默跳过）。`SpectrumModel`
  单独 `@Observable`，30 Hz 更新只重绘声场视图。
- 窄屏结构：顶栏一行（汉堡 / 品牌 / 当前筛选 / 队列）+ 搜索行（`onScrollGeometryChange`
  滚动收起）；分类抽屉覆盖在内容之上，**左缘右滑打开**（`DrawerGesture`，可测），
  点遮罩 / 抽屉上左滑 / 选中任意项都会关闭；
  声场面板在播放坞上方，收起后留一个「声场」入口。
- 宽屏结构：`NavigationSplitView` 必须是根视图（放进 `GeometryReader` 会在 iPad 上
  渲染成空窗口），宽度用 `onGeometryChange` 取；系统导航栏隐藏，侧栏折叠/展开用
  自己的 `sidebar.left` 按钮，避免顶部多出一条没有内容的空白。
- 图标：`Resources/AppIcon/` 是生成物（`scripts/make-icon.swift`，满幅近黑底 + 暖白环 +
  薄荷五柱，无透明、无圆角），`bundle.sh` 只做拷贝与 Info.plist 声明。
- 兜底：`serverDecode` 原生失败回落到 `/stream`；`wasmDecode` 失败明确提示。
- 实测：MOD raw 15,630 B、SC68 raw 16,758 B；首块后进度递增，无整曲 WAV 生成。

### 7.2 下一阶段

1. **长曲目 / 真机压测**：模拟器已跑 `-OrzStressSeek`（12 次 seek/pause，MOD：
   decoded 1,714,176 / rendered 764,416 / underruns 6 / maxBuffered 95,744 ≈ 2 秒；
   SC68 180 秒曲目 decoded 792,576 / rendered 705,599 / underruns 8 / seeks 0）；
   真机 underrun、后台切换、耳机线控仍需实测。
2. **跨端 conformance（已落地）**：`scripts/conformance.sh` 拉取 upstream v1.6.0
   的 23 格式 fixture 与 macOS arm64 报告，直接比对 Apple XCFramework 的 PCM
   float/int16 SHA-256、seek、lifecycle。22/22 fixture 通过；`thx` 在 pinned corpus
   无文件（upstream skipped）；SID 用 0.001 checkpoint 容差；MO3 的 seek 是 manifest
   声明的预期差异。该门禁不进入常规 CI（fixture 是外部音乐文件），发布前手动跑。
3. **真机**：iPhone SE3 / iPad Pro 12.9" 已安装并验证原生 MOD 解码；锁屏 / 控制中心 /
   耳机线控 / CarPlay 仍需人工点验。
4. **分发**：GPL-3.0-or-later 的源码提供、许可证页面、App Store 合规方案；
   未解决前只做自建分发 / 内测。
5. **与 Android 拉平的能力缺口**：本端现在缺 `seek` 快进与 `subsong` 切换，根因不在
   Apple 实现，而是 SDK 只给能力位、不给兜底与元数据。已登记到根目录
   [`Docs/backlog/orz-audio-core-backlog.md`](../../../Docs/backlog/orz-audio-core-backlog.md)：
   `P0-1`（SDK 内部渲染快进）、`P0-4`（subsong 元数据）、`P0-5`（ABI v1.1 发布），
   本端接收任务为 `P4-5`。2026-11-30 上游已实现（OrzAudioCore 1.5.0 / ABI 1.1），
   1.5.0 已发布并锁定；`P4-5` 已完成：进度条按 `SEEK | FAST_FORWARD` 判定，
   子歌菜单已接入（无法快进的格式仍然隐藏定位控件）。
6. **播放器生命周期（已落地，P4-6 前半）**：暂停静音 1.5s 后停 engine、EOS 释放 engine 与
   audio session、解码 chunk 复用 scratch 缓冲区；现由 SDK 的官方流式封装（`PCMStream`）承担，本端已收缩
   `NativePCMPlayer` 的 ring/解码泵骨架。

> 下沉边界与三端重复实现清单在同文件 `§下沉边界`；本目录不再单独维护第二份。
> v1.4.0 已覆盖 issue #6–#12 的主要诉求（apple-full、制品元数据、conformance、
> Android AAR、Web worker、build info/lockfile、Apple/Web 文档与许可证）。后续以
> upstream release 为准，不在本仓库重复维护解码构建。

## 8. 相关

- 应用说明与路线图：[README.md](../README.md)
- 工程范式：[02](02-swiftpm-project-conventions.md)
- 打包与 Info.plist：[04](04-packaging-native.md)
- UI 验收：[06](06-ui-acceptance.md)
- 应用生命周期与交付：[10](10-app-lifecycle-and-handoff.md)
