# OrzMusic · Android 客户端

[OrzGeeker/OrzMusic](https://github.com/OrzGeeker/OrzMusic) 的 Android 客户端。
后端是一个 **KeyGen Music / 芯片音乐 / 模块音乐**的曲库与播放服务(Swift Vapor),
这个工程消费它的 HTTP API。

> ⚠️ 仓库地址是 `OrzGeeker/OrzMusic`。GitHub 上**不存在** `OrzMC/OrzMusic`
> (OrzMC 是 Minecraft 插件组织;OrzGeeker 才是音乐项目)。

| | |
|---|---|
| 包名(Android) | `com.jokerhub.orzmusic.android` |
| 包名(Apple,预留) | `com.jokerhub.orzmusic.apple` |
| 目标设备 | **手机 / 平板 / TV / VR(Pico 2D 面板)** 同一 APK |
| minSdk / targetSdk | 29 / **36** |
| 权限 | `INTERNET` / 前台服务 / 通知 / WAKE_LOCK(不申请 `RECORD_AUDIO`) |
| 默认服务器 | `https://music.jokerhub.cn`(设置页可改自建地址) |
| 版本号 | 本目录 [`version.properties`](version.properties)(客户端版本唯一来源;服务端版本是仓库根 `VERSION`) |
| 发布渠道 | 见 [`publish.properties`](publish.properties);GitHub Release 由 `android-v*` tag 工作流产出 |

## 功能(当前实现)

界面和交互按 Web 播放器(`player.leaf` / `app.css` / `app.js`)重做,
并针对 TV / Pico 做了 10-foot 视觉调整:自绘图标、渐变深色背景、薄荷焦点环、
紧凑播放坞和宽屏「正在播放」双栏布局。详见 [docs/ui-parity.md](docs/ui-parity.md);
后台播放/声场/Pico 焦点见 [docs/playback.md](docs/playback.md)。

- **曲库**:5533+ 首,按模块 / 复古主机 / 芯片合成 / 常规音频**分组筛选**(点分组标题即筛整组),分页加载
- **歌曲表**:标题 / 艺术家 / 专辑 / 格式 / 大小 / 时长;窄屏自动减列
- **搜索**:顶栏全局搜索(歌曲名 + 艺术家,300ms 防抖),`/` 聚焦
- **艺术家**:列表 + 某位艺术家的全部曲目
- **歌单**:列表 + 详情 + **保存当前队列** + 加载 / 删除
- **播放队列**:右侧抽屉,显示当前项、点击播放、移除
- **播放坞**:进度条(点击/拖动/D-pad seek)、上一首 / 播放暂停 / 下一首、时间、音量 / 静音
- **全息声场**:播放坞上方的独立面板，PCM 实时 FFT，48 根对数频段柱；宽/窄屏自适应
- **正在播放**:全屏详情、±5/15 秒、音量、队列入口、定位当前曲目、**真实 PCM 声场**
- **后台播放**:ExoPlayer 在 `MediaSessionService` 里;按 HOME/锁屏继续播
- **通知栏 / 锁屏控制**:上一首 / 播放暂停 / 下一首 + 进度;点击通知回到 App
- **声场**:从 Media3 `AudioProcessor` 的 PCM 管线取数据,不申请录音权限
- **定位**:`/api/songs/{id}/location` 找到当前曲目所在页并滚动过去
- **快捷键**:空格播放暂停、`M` 静音、`N/P` 切歌、`L` 定位、`Q` 队列、`/` 搜索、`Esc` 关闭
- **设置**:切换服务器地址、测试连接(`/api/health`)、调试信息
- **自适应**:单个 APK 覆盖手机 / 平板 / TV / Pico；560dp 起表格式列表、840dp 起侧栏、
  900dp 起正在播放双栏，旋转和平板竖横屏都按可用宽度重排
- **TV**:`leanback` 启动入口、banner、D-pad 可走(`tv-material3` 的 Card/Button)
- **VR / Pico**:2D 面板按宽屏渲染;手柄触摸/扳机、摇杆方向、射线落点悬停聚焦均已适配；文本输入使用系统输入法

## 芯片格式怎么播

服务端把曲目分成三种播放策略 —— **完整口径在
[`Docs/format-support.md`](../../Docs/format-support.md)**(格式清单、数量、缓存与策略),
这里只记 Android 端的差异:

| 策略 | 本客户端 |
|---|---|
| `directFile`(mp3 / ogg / flac / m4a / aac / PCM WAV) | ✅ ExoPlayer 直接放 |
| `serverDecode`(sc68、压缩 WAV) | ✅ ExoPlayer 直接放 |
| `wasmDecode`(模块 / 芯片音乐) | ✅ 已编入的格式原生解码(OrzAudioCore + libopenmpt),其余回落网页播放器 |

`wasmDecode` 的服务端按设计只给原始文件。本项目用 **NDK 把
[OrzAudioCore](https://github.com/OrzGeeker/OrzAudioCore) 编成 `liborzaudio.so`**,
JNI 拿到 float PCM 后交给平台播放器。

目标形态(见 [`Docs/android-decoder-packaging.md`](../../Docs/android-decoder-packaging.md)):
`android-full` profile 覆盖全部 23 个格式,`serverDecode` 只作为旧客户端与
需要 ROM 的 SID 曲目的兜底。

```
/api/songs/:id/raw → cache/raw/<id>.mod
        ↓ JNI (OrzAudioCore android-full)
   PcmStream(解码线程 + 2 秒缓冲)
        ↓
   AudioTrack 流式输出(float PCM)
```

播放服务里的那个 `Player` 是 `OrzPlaybackPlayer`（Media3 `SimpleBasePlayer`）：
模块/芯片音乐走上面的本地流式管线，容器音频走内部 ExoPlayer。两者对
`MediaSession` 是同一个播放器，所以通知栏 / 锁屏 / 耳机线控 / 后台播放行为一致。
首播不再等全曲解码，也不再往 `cache/pcm/` 写 WAV。

多曲文件（NSF / SID / SC68 / D00）的子歌列表只在 service 里的解码器句柄上，
`MediaController` 通过两条自定义命令取：
`SUBSONGS`（返回 `SessionResult.extras` 里的四个数组）/ `PLAY_SUBSONG`（带 index）。
「正在播放」页据此显示 `♪ 当前子歌 · 总数` 胶囊，点开选曲，位置回到 0。

> 仓库里的 `.so` 已经是 `android-full` 构建(23 个格式,arm64 5.1MB / armv7 4.3MB),
> 由上游 `OrzAudioCore-<ver>-android-full` 资产的静态库 + 本地 JNI 胶水链接而成:
> `make sdk-android` 按 lock 下载官方 AAR 到 `clients/android/libs/`;应用直接消费该 AAR。
>
> 判断依据**只有运行时探测**:`OrzAudioCore.supportedFormats` 会拿
> `orz_get_format_count()` / `orz_get_format_info()` 与生成的清单求交集,
> 所以清单先行、二进制后到也不会播错。

### 重新编译 native 库

`.so` 来自官方 AAR(3 个 ABI 预编译),**普通构建不需要 NDK**。
只有要自己重编 JNI 时才需要(正常升级 SDK 不需要):

```bash
sdkmanager "ndk;27.0.12077973" "cmake;3.22.1"
bash ../OrzAudioCore/script/build-android-aar.sh --abi arm64-v8a
```

细节、版本约束、许可证见 <https://github.com/OrzGeeker/OrzAudioCore> 的 `SDK/Android/README.md`。

## 许可证

本目录(`app/` `core/` `audio-kit/`)按 **GPL-3.0-or-later** 分发,全文见
[`LICENSE`](LICENSE)。对外 SDK `com.orzgeeker:audio-core-android` 同样是
GPL-3.0-or-later:它静态链接了 `sidplayfp` / `sc68` / `asap` 等 GPL 解码器。

第三方组件与源码获取方式见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。
两条硬约束:

- 分发 APK/AAB 必须同时提供**同一 tag 的源码**与 native 重建脚本(GPLv3 §6)。
- **不要**在 App 里加签名校验 / Play Integrity 这类防篡改 —— 会被解释为阻止安装
  修改版,违反 GPLv3 §6 的反锁定条款。`scripts/store-check.sh` 会挡。

## 浏览与筛选

侧栏的分组标题（模块音乐 / 复古主机 / 芯片与合成 / 常规音频）是**可点的筛选项**：
点它按整组过滤（`?group=`），再点取消。窄屏没有侧栏，分组放在格式 chip 行最前面。
格式与分组二选一、格式优先，规则在 `core/browse/BrowseFilter`，与 Apple / Web 同一套语义。

## 架构

分层与跨端复用(Web / Apple / Desktop)见
[**docs/architecture.md**](docs/architecture.md)。

- 设置页里有「开源许可 / 源码」入口（GPLv3 §6），内容随 APK 打包
- `core/` —— **平台无关**(纯 Kotlin):DTO / `OrzMusicTransport` /
  `PlaybackQueue` / `PlaybackPolicy` / `OrzAudioPlayer` 契约 /
  `DecoderManifest` / `CacheKey`
- `app/` —— Android:Compose、Media3、文件缓存
- `audio-kit/` —— **平台解码 SDK(OrzAudioCore)**:JNI + 流式 AudioDecoder + WavFile + OrzAudioCore 源码 + `decoder-profile.json`;
  可发布为 `com.orzgeeker:audio-core-android:1.4.0`(见 [`audio-kit/README.md`](audio-kit/README.md))

规则:**业务语义写在 `core/`;不要在 UI/Player 里手写格式白名单或队列逻辑。**

解码清单由 `core/decoder-profile.json` 生成:

```bash
python3 clients/android/scripts/gen-core-manifest.py          # core 的策略清单
python3 clients/android/audio-kit/scripts/gen-manifest.py                  # SDK 的 DecoderManifest.generated.kt
python3 clients/android/audio-kit/scripts/gen-manifest.py --check          # CI 校验是否漂移
```

## 构建

```bash
cd clients/android
./gradlew assembleDebug
# → app/build/outputs/apk/debug/app-debug.apk

# 纯核心单测(队列 / 策略 / URL,不碰 Android)
./gradlew :core:test

# JVM 截图测试(TV / 手机两种尺寸,不碰设备)
./gradlew testDebugUnitTest
# → app/build/outputs/roborazzi/orzmusic-{tv,phone,tablet,tablet-landscape,queue,
#    nowplaying,nowplaying-phone,nowplaying-tablet}.png
```

> native 解码库已提交在 `audio-kit/src/main/jniLibs/{arm64-v8a,armeabi-v7a}/liborzaudio.so`,
> 所以普通构建不需要 NDK。重编方法见上面的「重新编译 native 库」。

## 安装 / 验收

设备脚本**不在本仓库** —— 通用 Android 流程(安装 / 验收 / 上架)统一在
[EasyIndie/EasyAndroid](https://github.com/EasyIndie/EasyAndroid)。
把它的 `tools/` 指向这里的 APK 即可,不需要复制脚本:

```bash
EASYANDROID=/path/to/EasyAndroid          # clone 一份即可
APK="$(pwd)/app/build/outputs/apk/debug/app-debug.apk"

# TCL 电视(必须走专用脚本,原因见 EasyAndroid 的 docs/03)
bash "$EASYANDROID/tools/tv-install.sh" "$APK"

# Pico 4 / 手机 / 平板
adb -s "$PICO_ADDR" install -r "$APK"

# 自截图(Pico 的 screencap 被 FLAG_SECURE 挡住)
bash "$EASYANDROID/tools/ui-dump.sh" com.jokerhub.orzmusic.android --launch
```

TV 上 D-pad 验收:进「曲库」→ 上下走格式筛选和歌曲列表 → 确认能播放 mp3/ogg 曲目。

### 验收记录(2026-11-16)

| 设备 | 系统 | 结果 |
|---|---|---|
| TCL 电视 | Android 11 / API 30 / armeabi-v7a | ✅ 装、启动、曲库 5533 首加载、D-pad 焦点、MP3 播放;MOD 原生解码播放(`Car Mechanic Simulator 2015`,WAV 实测 76.9s / 48kHz / stereo) |
| Pico 4 | Android 10 / API 29 / arm64-v8a | ✅ `adb install`、宽屏左导航 + 列表、曲库加载;MOD 原生解码播放(进度 0:02 / 1:16) |

> 电视验收时 Clash Meta 的代理把 `music.jokerhub.cn` 拦成 timeout,
> 屏保也会抢输入 —— 都是电视环境问题,不是 App 的 bug。
> 处理办法记在 [docs/backend-api.md](docs/backend-api.md#6-实机验收2026-11-16)。

### 验收记录(2026-11-20,10-foot 视觉与输入重做)

| 设备 | 结论 |
|---|---|
| TCL 电视 | ✅ D-pad 焦点环不缩放(列表行 1498x89 恒定)、播放 + 全息声场、正在播放双栏;`wm size/density` 模拟 800dp / 533dp 两档断点,布局按预期切换 |
| TCL 电视 | ✅ 搜索框:浏览态显示 `OK` 提示 → OK 才拉系统输入法(Sogou TV)→ 输入 `mode` 回车出结果 → BACK 关输入法、再 BACK 退出编辑 |
| Pico 4 | ✅ 侧栏 + 表格式列表、播放 + 声场实时刷新(两张自截图 md5 不同)、系统输入法正常拉起(`mInputShown=true`),不再用应用内键盘 |
| 两台 | ✅ 无 `FATAL` / `AndroidRuntime` 崩溃 |

> 断点是用 `adb shell wm size` / `wm density` 在电视上模拟的(400/533/800/1280dp),
> 验完已 `wm size reset` + `wm density reset`。判据看 UI 树里出现/消失的是
> 侧栏、表头、艺术家列、专辑/大小列,而不是靠截图。
>
> ⚠️ Pico 的**自截图拍不到系统输入法**(IME 是另一个窗口),只能用
> `dumpsys input_method` 的 `mInputShown` 判断。

### 验收记录(2026-11-20,迁入本仓库后的 0.7.0)

| 项 | 结论 |
|---|---|
| GitHub Release 产物 | ✅ `store-check.sh --apk/--aab` 直接检查**已发布的** 0.7.0:包名 / versionName=0.7.0 / versionCode=700 / 非 debuggable / 无 debug 钩子 / 指纹 `d8121929…` 与 `signing-manifest.txt` 一致 / AAB 结构与 arm64 齐备 |
| Pico 4 装**正式包** | ✅ 先 `adb uninstall`(与 debug 签名不同),再装 `OrzMusic-android-0.7.0.apk`;`versionName=0.7.0` 且 flags 里**没有 DEBUGGABLE**;冷启动 `Status: ok`,前台是 `MainActivity`,`PlaybackService` 起来、系统侧已登记 AVRCP media session;无 `FATAL` |
| Pico 4 装**回 debug 包** | ✅ 由本仓库 `./gradlew :app:assembleDebug` 构建后安装,`ui-dump.sh` 自截图正常(曲库 5533 首、宽屏侧栏 + 表格),验证完恢复成 debug(自截图钩子只在 debug 里) |
| TCL 电视(Android 11 / armeabi-v7a) | ✅ `tv-install.sh` 走 TGuard 图形化安装器;1920x1080 下侧栏 + 表格正常,曲库 5533 首;D-pad:侧栏 ↔ 曲库、列表内逐行移动,焦点环恒为 1498x89(不缩放);播放 XM(`Half Side Products`)成功 —— `AudioPlaybackConfiguration state:started`、`PlaybackService` 前台、进度 0:18 → 0:25 递增,无 `FATAL` |

> 结论:**迁入本仓库后构建出的包,与迁出前行为一致**;正式包能装、能起、能注册媒体会话,
> debug 包的自截图链路没坏,电视上 D-pad 与原生解码(MOD/XM → `liborzaudio`,armv7)也正常。
> 电视装机走 `tv-install.sh`(TCL 禁用 `adb install`,约 60~80s),不用试普通安装。

## 商店物料

**品牌只有一个来源**:服务端仓库的 `Resources/Public/brand/orz-logo.svg`(母版)
与 `orz-logo-512.png`(商店 512 图标)。客户端不再另画一套:

```bash
bash clients/android/scripts/sync-brand-assets.sh   # 拷贝 512 图标 + 重出下面两张图
```

| 文件 | 用途 |
|---|---|
| `store/assets/icon-512.png` | Play 图标 512×512(32 位 PNG) |
| `store/assets/feature-graphic-1024x500.png` | Play 特色图片 |
| `store/assets/screenshots/phone-01..03` | 手机截图 1080×1920(曲库 / 播放 / 正在播放) |
| `store/assets/screenshots/tablet-01-library.png` | 平板截图 1200×1600 |
| `store/assets/screenshots/tv-01..02` | TV 截图 1920×1080(曲库 / 正在播放) |
| `app/src/main/res/drawable/banner.png` | TV 启动器 banner 320×180(同一张图) |

> 手机 / 平板的截图是**在电视上用 `wm size` + `wm density` 模拟对应 dp 宽**后,
> 用 `tools/ui-dump.sh` 自截图拿到的(仓库里没有手机真机)。
> 启动图标(`ic_launcher_foreground.xml`)是按 `orz-logo.svg` 的几何换算出的矢量:
> 暖白圆环 + 薄荷五柱,外沿收在 66dp 安全区内;背景色 `#0B0D0C` 与品牌底色一致。

## 服务器

默认连官方实例 `https://music.jokerhub.cn`。设置页可改成自建:

```
https://你的域名/            # 必须能被设备访问
http://192.0.2.10:8080/      # 局域网调试(清单里允许了 cleartext)
```

后端仓库的部署方式见它自己的 `Docs/deployment.md`。

## 已知限制

- **未编入的芯片格式**(`nsf` / `spc` / `sid` / `ahx` / `sap` / `v2m` / adplug 系)在
  `android-full` profile 重建之前会提示「没有编进原生解码器」并回落到「网页播放器」。
  运行时真相以 `OrzAudioCore.supportedFormats` 为准,见
  [`Docs/android-decoder-packaging.md`](../../Docs/android-decoder-packaging.md)。
- 歌单已支持「保存当前队列 / 加载 / 删除」,但还没有改名和逐首排序。
- 专辑页未做:后端当前库 `totalAlbums = 0`,没有真实数据可验。
- 没有登录/账号:后端本身无鉴权。
- 没有封面图:后端专辑无 artwork,界面用格式徽标代替。
- **Web 的管理员目录导入没有移植** —— 浏览器文件选择器 + 管理令牌属于管理端能力。
- **Pico 的系统 BACK 最终由 VRSHELL 抢回焦点**;App 已用 `BackHandler` + Activity 消费 + 焦点恢复兜底,
  覆盖层都提供屏幕上的关闭/完成按钮,`Esc` 也可用。详见 [docs/playback.md](docs/playback.md)。
- 通知栏的「上一首/下一首」依赖 App 进程里的 ViewModel 队列;从最近任务划掉后,
  通知栏仍可控制当前曲目,但切歌需要重新打开 App。

## 上架

```bash
# 1) 本地出签名包(需要 keystore.properties + release.jks,两者都 gitignore)
./gradlew :app:assembleRelease :app:bundleRelease

# 2) 机器能查的自检(包名 / 版本 / 签名 / ABI / 非 debuggable)
bash scripts/store-check.sh --target play
#    也可以直接检查**已发布的产物**(例如下载回来的 Release 附件):
#    bash scripts/store-check.sh --apk OrzMusic-android-0.7.0.apk --aab OrzMusic-android-0.7.0.aab

# 3) 准备发版提交(写 version.properties + CHANGELOG,推到 release/android-x.y.z 分支)
bash scripts/android-release.sh --version 0.7.0
#    → 开 PR → 合并(rebase,保留 "release: prepare x.y.z" 提交信息)

# 4) 回到 main 拉一次,打 android-v<version> tag → CI 出签名 APK/AAB + Release
git checkout main && git pull
bash scripts/android-release.sh --tag
```

### CI 里的分工(2026-11-20 起)

tag 推上去之后由两个 job 完成,签名与校验逻辑**不再写在本仓库**:

| 阶段 | 谁做 | 做什么 |
|---|---|---|
| 构建 | 本仓库 | `./gradlew :app:assembleRelease :app:bundleRelease` |
| 密钥还原 / 校验 / manifest | [EasyRelease](https://github.com/EasyIndie/EasyRelease) 的 `android-v0.3.0` | base64 → `release.jks` + `keystore.properties`;校验包名 / 版本 / 非 debuggable / `UiDumpReceiver` / ABI / `targetSdk ≥ 36` / 签名指纹 / AAB 结构与 jarsigner;产出 `android-manifest.json` |
| Release 资产与正文 | 本仓库 `publish` job | 重命名成 `OrzMusic-android-<version>.{apk,aab}` 并发 Release |

升级校验规则(比如商店抬高了 targetSdk 门槛)改 EasyRelease 一处,所有仓库一起生效;
本仓库只用 `android-release.yml` 里的 `uses: ...@android-v0.3.0` 一行控制版本。

人工资料清单见 [`store/play.md`](store/play.md) / [`store/cn.md`](store/cn.md)。
通用流程(签名策略、上架材料、设备操作)在
[EasyIndie/EasyAndroid](https://github.com/EasyIndie/EasyAndroid) 的 `docs/06` / `docs/11`。
