# Changelog

## [0.3.2] — 2026-12-30

### 变更

- 见下方各 PR / commit。

## [0.3.1] — 2026-12-30

### 变更

- 见下方各 PR / commit。

## [0.3.0] — 2026-12-30

### 变更

- 见下方各 PR / commit。

## [Unreleased]

### 依赖

- **解码核心升级到 OrzAudioCore 1.6.1**：vendored ASAP 8.0.0 → 8.0.1（满足上游许可回复中的版本要求），ABI 1.1 与格式清单不变，full/server fingerprint 更新为 `orzaudio-1.6.1-{full,server}-459e7e469680`，旧 raw/WAV 缓存自动失效；三端 SDK、`THIRD_PARTY_NOTICES` 与合规台账同步。

### 新增

- **Web 版本可辨识**：所有 HTTP 响应新增 `X-OrzMusic-Version`（及配置了 `GIT_COMMIT` 时的
  `X-OrzMusic-Commit`）响应头；首页侧栏底部、`/license` `/privacy` 页头与分享页底部显示
  `服务端 v<版本>`，页面 `<meta name="orzmusic-version">` 同步输出；`/api/health` 保持既有版本字段。
- **WEB-06 播放列表写保护**：`POST/PUT/DELETE /api/playlists*` 挂 `AdminAPITokenMiddleware`
  （未配置 `ADMIN_API_TOKEN` 时返回 503，缺少/错误 token 返回 401），读接口保持公开；
  前端保存/删除播放列表时附带会话令牌，并在队列面板显示只读/缺令牌提示。
- **WEB-08 限流**：`RateLimitMiddleware` 按客户端 IP 令牌桶限制 `/api/songs/:id/stream`
  与播放列表写操作，超限返回 `429` + `Retry-After` + `{"error":"rate_limited"}`；
  默认 stream 30 次突发 / 0.5 每秒补充，写操作 10 次突发 / 0.2 每秒补充，可用环境变量覆盖。
- **WEB-07 应用侧 HSTS**：HTTPS（含反代 `X-Forwarded-Proto: https`）响应带
  `Strict-Transport-Security: max-age=31536000; includeSubDomains`；80→443 反代示例写入
  `Docs/deployment.md`。
- **WEB-09 robots / sitemap / OG**：新增 `/robots.txt`（Disallow `/api/admin`、`/api/diagnostics`）、
  `/sitemap.xml`（首页 + 全部曲目分享页），首页补齐 canonical、`og:*` 与 `twitter:*` 元信息。
- **APP-08 / APP-09 App Store 资料**：ASC 已配置分类 MUSIC、年龄分级 4+、版权、
  三语（zh-Hant / zh-Hans / en-US）应用与版本本地化、隐私政策/支持/营销 URL、iOS 与 macOS 审核备注；
  新增 iPhone 6.9" 截图 `clients/apple/store/screenshots/ios-6.9-{home,sidebar}.png`。
- 新增测试 `Tests/AppTests/WebComplianceTests.swift`（7 例：播放列表鉴权/503 fail-closed、
  HSTS、限流与补充、robots/sitemap、首页 OG），浏览器测试 `ui-playlists.test.mjs` 覆盖令牌与错误提示。

- **`/license` 与 `/privacy` 页面**（WEB-02 / WEB-03）：`LegalController` 渲染 GPLv3 全文、
  第三方组件声明、对应源码链接（应用 tag 取 `AppVersion`，OrzAudioCore tag 取 lock 文件）
  与隐私政策；内容来自 `Resources/Legal/`（由 `script/sync-legal.sh` 从
  `clients/android/LICENSE`、`clients/apple/THIRD_PARTY_NOTICES.md`、
  `Docs/compliance/privacy-policy.md` 同步，测试会校验一致性）。
- 隐私政策提升为三端共用唯一来源 `Docs/compliance/privacy-policy.md`，补齐 Cookie / 浏览器本地存储
  小节与联系邮箱。新增 `MarkdownLite`（只渲染两份文档用到的语法子集）与 `LegalControllerTests`（4 例）。
- 侧栏底部新增固定的 `legal-links`（许可与源码 / 隐私政策）（WEB-04）。

## [0.2.0] — 2026-12-13

### 新增

- **外链独立播放器与分享页**（issue #19）：新增 `GET /s/:id`（可分享的独立页面）与
  `GET /embed/:id`（`<iframe>` 嵌入版，实测 360×120）。页面服务端渲染 Open Graph /
  Twitter `summary_large_image` 元数据（标题、艺术家、专辑、格式、时长、`og:audio`），
  `og:image` 为新做的 1.91:1 卡片图 `Resources/Public/brand/orz-og-1200x630.png`。
  播放直接复用 `/audio/player.js` 的 `OrzAudioPlayer`，directFile / wasmDecode /
  serverDecode 三条策略与主播放页同一条路径，不复制解码逻辑。
- **播放模式**（Web 主播放器）：顺序播放（默认）/ 列表循环 / 单曲循环 / 随机，
  选择存 `localStorage`（`orz.playMode`，管理令牌仍只进 `sessionStorage`）。
  以前播完列表最后一首就停住、要再点一次；现在「列表循环」回到第一首，
  「单曲循环」在播完时重复当前曲目（手动下一首仍前进，按各家播放器约定）。
- **分享页播放模式**：`/s/:id?mode=loop` 让分享出去的链接默认循环；分享页与嵌入卡片内
  可切换「单次播放 / 单曲循环」，切换会同步地址栏、复制链接与嵌入代码。
  主播放器在「单曲循环」下复制分享链接会自动带 `?mode=loop`。
- 新增环境变量 **`PUBLIC_BASE_URL`**：反代后 Host 不是对外域名时必配，
  否则 OG 里的绝对地址会取到内网地址。

### 变更

- **播放坞重排**：主控制组（上一首/播放/下一首）固定窗口居中，时间/分享/播放模式作为
  `.transport-meta` 次级信息浮在右侧，音量独立；两个新按钮收敛为 28px 图标按钮
  （可点区域 44×44），非默认播放模式才高亮。
- **图标全量 SVG 化**：关闭/菜单/搜索/上传/折叠/队列移除/删除歌单/提示关闭等按钮
  一律改用内联 SVG，列表行播放三角改用 CSS mask，单曲循环的数字也画成 path ——
  避免 emoji / 字体字形在 macOS、Windows、Android、Linux 上渲染不一致。
- **分享页动作区上移到页头**：复制链接 / 复制嵌入代码 / 分享… 三个图标按钮放在品牌行右侧，
  页面不再展示 `<iframe>` 代码块；同时移除「分享到 X」按钮（没有平台支持站内播放，
  专用按钮只省一次粘贴）。
- **分享页垂直间距校准**：统一到 16/12/6/20/14 的节奏，状态提示并入署名行，
  复制成功/失败不再顶动布局或留出空洞。

### 修复

- **分享页不再伪造 `og:audio`**：`wasmDecode` 策略的 `/stream` 只是把原始模块字节吐回来，
  之前标成 `audio/wav` 会让抓取方拿到放不出来的东西；现在只有 `directFile`（`/raw`）
  与 `serverDecode`（转码 WAV）才输出 `og:audio`。
- **嵌入版撑破 iframe**：`.share-page` 的 `place-items:center` 让卡片按 max-content 撑宽
  （360 的 iframe 里变成 405 宽、高度塞不下被裁）；嵌入模式改 `display:block` 并收紧
  字号与内边距。
- **窄屏播放坞断点失效**：断点规则被追加到文件末尾的另一个 `@media(max-width:1000px)` 里，
  覆盖了 840 的单列布局，导致 ≤1000px 时时间与「下一首」重叠、图标被裁。

### 测试

- `Tests/AppTests/SharePageTests.swift`（9 例）、`Tests/Browser/share-page.test.mjs`（14 例）、
  `Tests/Browser/playback-mode.test.mjs`（11 例）、`Tests/Browser/icons-svg.test.mjs`（9 例，
  扫描前端资源禁止图标字形、禁止 SVG 内使用 `<text>`）。
- `swift test` 123 例、`node --test Tests/Browser/*.test.mjs` 172 例全过。

## [0.1.7] — 2026-12-04

### 修复
- **`/api/scan` 逐文件泄漏 2 个 pipe fd**（issue #125）：`ProcessRunner` 以前在
  `terminationHandler` 里 `readDataToEndOfFile()` 读完就不再管 pipe。Linux
  （swift-corelibs-foundation）上 `FileHandle` 析构不保证 `close(2)`，每个走 ffmpeg CLI
  的文件固定漏 2 个 pipe 读端；Docker 默认 `nofile=1024` 时导入约 448 首后 EMFILE，
  剩余文件全部计入 `failedFiles` 且日志里没有任何错误，随后 `POST /api/upload` 也连带 500。
  现在读端读到 EOF 后显式关闭，超时路径（SIGTERM → SIGKILL）与启动失败路径同样关闭。
  同时改为**子进程运行期间并发排空 pipe**：旧实现等进程退出后才读，输出超过 pipe 缓冲
  （Linux 64 KiB）时子进程会卡死在 `write(2)` 上永远退不出去。
  新增 `Tests/AppTests/ProcessRunnerTests.swift`（fd 增长、启动失败、超时、大输出、退出码）。

### 变更
- **扫描失败可观测**：`POST /api/scan` 的响应新增 `failedReasons`（原因分类 → 次数，例如
  `{"too_many_open_files": 5085}`）与 `failedSamples`（前 10 条路径 + 原始错误）；
  单文件失败现在按 `error` 级别写日志（带 `path`/`reason`/`error`），扫描结束再记一条汇总。
  以前只有 `failedFiles` 一个数字，`LOG_LEVEL=debug` 也看不到原因。

## [0.1.6] — 2026-12-03

### 变更
- **`sc68` 改回 Web 本地解码**：`AudioFormat.playStrategy` 以前把 sc68 标成
  `serverDecode`，理由是「68K 模拟在 WASM 里极慢」。实测（6 首真实 sc68）
  WASM 侧是「open 时一次性解码、之后近乎零成本」，open 100–230ms —— 那个理由
  已经过期。改回 `wasmDecode` 后 Web 不再为 sc68 生成/读取服务端 WAV，
  `DecodeCacheWarmupService` 也不再预热它。
  见 `Docs/backlog/streaming-roadmap.md` 的 `W-1`。

### 修复
- **`playStrategy` 被当成命令而不是提示**（Web）：`serverDecode` 曲目现在先试本地
  WASM 解码，失败才回落服务端流，并记住该格式（本次会话不再重试）。这样
  subsong / 样本级 seek 保留在本地，也省掉服务端 CPU 与 WAV 缓存。
  新增 `Tests/Browser/play-strategy.test.mjs`。

## [0.1.5] — 2026-12-03

### 修复
- **列表行单击即播放**：以前是「单击选中 + 双击播放」，网页上没有任何提示，
  首次使用的人不会想到要双击，也与 Apple/Android「点一下就开始」不一致。
  新增 `Tests/Browser/row-click.test.mjs` 防止退回双击。
- **点当前行 = 播放/暂停切换**（`rowAction`），与 Apple/Android 一致。
- **行首播放指示改成 5 根柱**：播放中跳动、暂停时静止（`.is-paused`），
  与 Apple `PlayingBars` / Android `PlayBars` 同一套动画参数，口径见 `Docs/row-states.md`。

### 变更
- （下一批改动）

## [0.1.4] — 2026-12-03

### 新增
- **Web 侧栏支持按分类筛选**：分组标题（模块音乐 / 复古主机 / 芯片与合成 / 常规音频）
  从 `<h2>` 文本变成按钮，点它发 `?group=…`、再点取消；与 `?format=` 互斥
  （格式优先），顶栏标题同步。新增 `Tests/Browser/group-filter.test.mjs` 8 例，
  钉住"点击到底发了什么请求"。
- **`/api/songs/formats` 带上分组**：每个格式返回 `group`，另给一份
  `groups: {id: [formats]}` —— 这就是 `?group=` 过滤时用的同一张表，
  客户端不必再维护第二份，分组计数与列表条数不会再打架。

### 变更
- **Web 外壳断点 720 → 840**：侧栏抽屉化与播放坞单行都跟 840 走，与 Apple/Android
  一致；列降级仍按 1000。三端口径见 `Docs/responsive.md`。

## [0.1.3] — 2026-12-02

### 新增
- **按分类筛选**：`GET /api/songs` 与 `/api/songs/search` 支持 `group=modules|retro|synth|standard`，
  服务端把分组展开成格式集合做 `IN` 查询（`Sources/App/Services/SongGroupFilter.swift`）。
  `format` 比 `group` 具体，两个都给时以 `format` 为准；未知分组返回 400，不静默忽略。
  分组表与 `decoder-manifest.json` 的一致性由 `SongGroupFilterTests` 守住。
- **页面备案号占位（默认不显示）**：`ICP_FILING_NUMBER` / `POLICE_FILING_NUMBER` /
  `SOURCE_CODE_URL` 三个环境变量，配了就渲染在侧栏底部并链接到工信部/公安部查询入口，
  不配就**整块不输出**（服务端判定，不是 CSS 隐藏），页面与之前完全一致。
  上线合规的完整清单在 `Docs/compliance/`。

### 变更
- **外壳断点从 720 提到 840**：侧栏抽屉化与播放坞单行都跟 840 走，与 Apple
  （`width >= 840`）和 Android（`maxWidth >= 840.dp`）一致；721–840 区间不再出现
  "Web 常驻侧栏、另两端已窄屏"。列降级仍按 1000（隐藏专辑/大小/音量）。
  三端口径见 `Docs/responsive.md`。

## [0.1.2] — 2026-12-02

### 变更
- **Web 进度条支持拖动预览**：按下即进入拖动态、移动时填充/时间/气泡跟手，
  抬手才真正 `player.seek()`（对齐 Apple `Slider` 的 `scrubValue` 与 Android
  `SeekBar` 的 `previewFraction`）。解码线程确认前进度停在拖动位置，不再回弹。

## [0.1.1] — 2026-12-02

### 修复
- **Web 拖动进度条后没声音**：worker 调 `orz_decoder_seek()` 时把毫秒数当 Number 传，
  而 ABI 1.1 的这个参数是 `uint64_t`，Emscripten（`WASM_BIGINT`）只接受 BigInt，
  于是抛 `Cannot convert … to a BigInt` → worker 报错、ring 停在空缓冲。
  现在统一用 `BigInt(ms)`（`Resources/Public/audio/orz-decoder-worker.js`），
  并给 worker URL 换版本号强制刷新缓存；新增 `Tests/Browser/worker-seek.test.mjs`
  对 mod（原生 seek）/ nsf（SDK 快进）/ sid（JS 兜底）三条路径做端到端断言。

## [0.1.0] — 2026-12-02

### 新增
- `GET /api/songs` 的 `SongResponse` 增加 **`sha256`**（CAS 内容哈希）。客户端原始文件
  缓存用它（而不是 `id`）做键，重扫/换 CDN 不会命中旧文件；老客户端忽略该字段，
  新客户端连老服务端时回退到 `id`，双向兼容（`Docs/api.md` 已同步）。
- 服务端解码核心升到 **OrzAudioCore 1.6.0**（ABI 1.1）：`d00` 子歌枚举，
  `ORZ_CAP_SEEK_FAST_FORWARD` 让 `nsf`/`ym`/`bp` 也能定位，`orz_get_subsong_info()`
  返回标题/时长/默认项。`serverDecode` 的 WAV 输出因此覆盖更多格式的定位能力。

### 变更
- Web WASM 资产重新安装并提交：`Resources/Public/audio/orz_audio{,_builtin}.wasm|js`
  现在都是 1.6.0（浏览器端同样拿到 ABI 1.1 的 seek/子歌能力）。
- `audio-core-sdk.lock.json` 重新生成（15 个资产，含 `macos-x86_64` /
  `linux-aarch64` / `windows-arm64`）；`CACHE_NAMESPACE` →
  `orzaudio-1.6.0-full-a107c62bbe34`，服务端 PCM WAV 缓存与客户端 raw 缓存
  都会按新命名空间重建（旧文件可留待 `make maintain-decode-cache` 清理）。
- 依次跨过 1.4.0 / 1.5.0：lock schema v1、`orz_build_info()` 返回
  profile/cacheNamespace、Apple/Android 客户端改为直接消费官方制品（AAR /
  XCFramework + `OrzAudioCoreStream`）。
- 格式集合不变：服务端/Web/Android 仍是 23 个解码格式，应用层仍是 27 种格式。

## [0.0.13] — 2026-11-22

### 变更
- 解码核心升级到 **OrzAudioCore 1.3.1**（`audio-core-sdk.lock.json`，服务端/Web/Android
  五个资产按新校验和重新锁定）。上游把 adplug 的打包路径从「先写 `/tmp/adplug_N.<ext>`
  再用 `CProvider_Filesystem` 读回」改成直接实现 `CFileProvider` 读内存，因此
  `amd`、`d00`、`hsc`、`rad` 在没有 `/tmp` 的环境不再 `status=-4`（格式不支持/数据损坏）。
- Web WASM 资产重新安装并提交（`Resources/Public/audio/orz_audio{,_builtin}.wasm`），
  `orz_build_info()` 变为 `orzcore-1.3.1-m1`。已有的 PCM/WAV 缓存键随之失效、按需重建；
  格式集合不变（仍是 23 个，服务端/Web 侧 27 种应用层格式的映射不动）。
- `Docs/format-support.md` 与 `AGENTS.md` 的 SDK 版本口径同步到 1.3.1。

### 修复
- `docker-compose.yml` / `docker-compose.production.yml` 把宿主 `./data` 绑到容器的
  `/app/data`：`serverDecode` 命中统计（`decode-hits.json`）不再随容器重建/发版升级清零，
  `make warm-decode-cache` 的 `MIN_HITS` 预热策略不会再退化成「没有数据」
  （`DECODE_HIT_STATS_DIR` 可覆盖）。

## [0.0.12] — 2026-11-21

### 新增
- `serverDecode` 命中统计：`SongController` 在走服务端转码时按格式计数，进程内累加、
  每 30 秒落盘到 `data/decode-hits.json`（`DECODE_HIT_STATS_PATH` 可覆盖；写盘失败只打日志）。
  CLI 新增 `--print-hits`（`make decode-hits`）查看各格式命中次数与最近一次命中时间。
- `make warm-decode-cache` 支持按命中收敛：`MIN_HITS` / `HITS_WINDOW_DAYS` 只预热
  「最近确实被请求过」的格式，不再按格式全量重解；汇总里新增 `skippedNoRecentHits`。

### 变更
- 解码核心升级到 **OrzAudioCore 1.3.0**（`audio-core-sdk.lock.json`，新增 Android 产物）。
  服务端/Web 的二进制资产按新校验和重新锁定，`orz_build_info()` 变为 `orzcore-1.3.0-m1`，
  已有的 PCM/WAV 缓存键随之失效、会按需重建（格式集合不变，仍是 23 个）。

## [0.0.11] — 2026-09-28

### 修复
- 触屏设备的文本输入框字号提升到 16px，修复 iOS Safari 聚焦输入框时强制放大页面且
  不还原的问题。按主指针 `(hover:none) and (pointer:coarse)` 判定而非视口宽度，
  iPad 与横屏手机同样覆盖，触屏笔记本保留原有桌面排版，且不禁用双指缩放（#12）。
- 播放期间申请 Screen Wake Lock 保持屏幕常亮，并接入 Media Session：锁屏/通知栏显示
  曲目元数据与播放状态、同步进度、支持播放/暂停与上/下一首、快进快退。页面隐藏后
  回到前台自动重取；不支持时（非安全上下文、iOS < 16.4、低电量模式、权限被拒）
  静默降级，不影响播放（#13）。
- `Package.swift` 的 `OrzAudioCore` library product 重命名为 `OrzAudioKit`，消除其产物
  `libOrzAudioCore.a` 与 SDK 提供的 `libOrzAudioCore.dylib` 重名、在默认 swiftbuild
  引擎下遮蔽真正 C 库导致 `_orz_*` 符号全部未定义的问题（#14）。

### 文档
- `AGENTS.md` 补记跑测试的两个环境前置条件：keygenmusic submodule 需先初始化、原生
  SDK 产物需先安装，以及 library product 与 SDK 同名遮蔽的排查方法（#17）。

## [0.0.10] — 2026-09-11

### 修复
- `release-smoke.sh` 在 Windows/MSYS（git-bash、MSYS2）下不再用 `curl -o /dev/null`：
  mingw 版 curl 不认 `/dev/null`，写 body 失败退出 23，让第 3 节静态交付三项假 FAIL；
  现在按平台选择可移植空设备（MSYS/MINGW/CYGWIN 用 `NUL`）（#10）。
- `release-smoke.sh` 第 2/4/5 节不再因前段失败而静默跳过：首页、格式统计、搜索接口
  无条件执行并打印结果，避免把「脚本不可移植」误读成「接口坏了」（#10）。
- 同类问题一并修复 `native-up.sh` / `native-status.sh`：MSYS/MINGW 下改用 `NUL`，
  不再因 `curl -o /dev/null` 退出 23 而把已占用端口误判为可用。
- 把 `Tests/AppTests/release-smoke-test.sh` 纳入 `make script-test`，并新增 NUL 设备
  与“前段失败仍执行后续检查”两项回归用例。

## [0.0.9] — 2026-09-11

### 修复
- `db-backup.sh` 改用 `sh -c` 把容器内 `/tmp` 备份路径传给容器 shell，不再作为独立参数
  交给原生 `docker.exe`：修复 Windows + MSYS/git-bash 路径转换把 `/tmp/x.dump` 改写成
  宿主 `C:\...\Temp\x.dump`、导致 `release-upgrade` 第 3 步中止的问题（#8）。
- `release-smoke.sh` 不再硬依赖 `python3` 且不再静默吞掉解析错误：优先 `jq`，回退
  `python3` / `python`，并用真实解析探针验证（避开 Microsoft Store 的 `python3` 占位
  别名）；没有可用解析器时明确报错退出，非法 JSON 也会单独提示，不再表现为接口字段
  全空的假 FAIL。`release-preflight.sh` 增加解析器前置检查（#7）。

### 文档
- 部署文档与 `DEPLOYMENT.txt` 补充 Windows/MSYS 注意事项（`BACKUP_DIR` 用宿主绝对
  路径、JSON 解析器要求）。

## [0.0.8] — 2026-09-11

### 修复
- 官方 Compose 默认给 `app` / `db` 容器加 `restart: unless-stopped`：宿主或 Docker 重启、
  容器崩溃后自动恢复，不再出现“静默宕机 12 小时”；一次性 `cas-init` 仍为 `restart: "no"`（#2）。
- `db` 不再向宿主全网卡发布 5432：`docker-compose.yml` 收敛为 `127.0.0.1:5432:5432`
  （仅供本机调试），叠加 `docker-compose.production.yml` 后不向宿主发布端口（#4）。
- `ADMIN_API_TOKEN` 缺失时服务启动打印明确 WARN（覆盖所有启动路径），`/api/health`
  的 `adminApi` 字段保持不变；`release-smoke` 在调用方提供了令牌、服务端却报告
  `adminApi: disabled` 时判定失败，避免管理 API 被静默关闭（#3）。
- 修复 `script/db-backup.sh` 与 `Tests/AppTests/db-backup-test.sh` 在 macOS 自带
  bash 3.2 下 `set -u` 展开空数组报 `unbound variable` 的问题；`db-backup-test.sh`
  同时加入 `make script-test`，并让不可写目录用例做真实断言。

### 文档
- 部署文档与 README 明确 `ADMIN_API_TOKEN` 没有隐式回退来源、缺失时的告警位置与
  健康检查字段，并补充容器自愈与数据库端口暴露口径。

## [0.0.7] — 2026-08-05

### 优化
- 前端按服务端管理 API 状态自适应：`/api/health` 新增 `adminApi` 字段
  （`enabled`/`disabled`）。服务端未配置 `ADMIN_API_TOKEN` 时，播放器隐藏"导入"
  入口，`I` 快捷键不再触发、也不在快捷键帮助中展示。

### 说明
- 中间架构 tag（`<version>-amd64/-arm64`）会保留在 GHCR：GitHub 不提供容器镜像
  tag 级删除，且 per-arch 版本是合并后多架构 index 的依赖。发布工作流不再尝试
  清理这些 tag（它们无害，`vX.Y.Z` 才是规范引用）；无 tag 版本由定时清理工作流处理。

## [0.0.6] — 2026-08-05

### 新增
- 发布镜像同时支持 `linux/amd64` 与 `linux/arm64`（原生 runner 并行构建后合并
  多架构 manifest），Apple Silicon 生产机无需额外配置即可直接拉取对应架构。
- 新增发布后自动化验证工作流 `verify-release.yml`：发布后对部署包执行真实
  PostgreSQL 升级、冒烟检查与管理 API 门控验证，确保 Release 制品可正常工作。
- 新增 GHCR 保留策略工作流 `ghcr-cleanup.yml`：每周清理 untagged 镜像版本
  （保留 7 天），避免发布产生的中间架构镜像持续占用存储。

### 优化
- 发布工作流改为在 `ubuntu-24.04` 与 `ubuntu-24.04-arm` 原生 runner 上并行构建
  amd64/arm64，不再使用 QEMU 仿真，显著缩短 arm64 构建时间。
- 部署脚本测试 `make script-test` 接入发布工作流 CI。
- `docker-compose.yml` 钉死 `name: orzmusic`：Compose 不再随部署包目录名变化
  创建全新项目与 volume，按版本目录升级时数据可靠复用；仍可用 `COMPOSE_PROJECT_NAME`
  覆盖实现多实例隔离。

### 修复
- `db-backup.sh` 与 `release-upgrade.sh` 的 Compose 配置参数语义统一为
  `COMPOSE_BASE`（空格分隔的 `-f` 参数），修复设置 `COMPOSE_FILE` 时数据库备份
  必然失败的问题。
- 数据库备份文件名改用部署包 `VERSION` 文件，digest 镜像引用下不再产生晦涩的
  64 位十六进制文件名。

### 文档
- 部署文档补充：Compose 项目名由 `name: orzmusic` 兜底（早期版本需手动保持一致）、
  arm64 镜像支持、发布制品生命周期与 untagged 清理说明。

## [0.0.5] — 2026-08-04

### 新增
- 前端"导入本地目录"支持实时上传进度（按字节加权），导入面板样式优化，新增 `I` 快捷键。
- 上传面板的"选择目录 / 选择文件"直接用按钮标题区分，移除多余标签；隐藏的原生文件输入保留可访问性。
- 新增生产扫描脚本和部署包内 `make scan` 入口，支持
  `MUSIC_DIR=/absolute/path/to/music make scan` 一键临时启动 scanner 并触发扫描。
- Native 部署脚本加固：端口占用检测、子进程启动失败快速退出、托管/未托管服务状态区分；新增 `make script-test` 运行部署脚本测试。
- 服务端管理 API 错误的中文提示：`503 admin_api_disabled` 提示需配置 `ADMIN_API_TOKEN`，`401 unauthorized` 提示管理令牌不正确。

### 优化
- 测试套件从 XCTest/XCTVapor 迁移到 swift-testing/VaporTesting：无 Xcode 环境
  （CLT SDK 无 `XCTest.framework`）下 `swift test` 可直接运行。
- 全面采用 async/await：中间件改用 `AsyncMiddleware`，测试与应用生命周期使用
  `Application.make` + `asyncShutdown`，移除全部同步 `EventLoopFuture` / `.wait()` 用法。
- 依赖升级到最新版本：Vapor 4.122.0、Fluent 4.13.0、FluentKit 1.57.0、
  FluentPostgresDriver 2.12.0、FluentSQLiteDriver 4.9.0、Leaf 4.5.2。

### 修复
- 修复未填写管理令牌时选择文件/文件夹后上传任务永久停留在"等待中"：现在标记为
  可重试失败并提示先填写令牌。
- 修正生产 Compose 覆盖配置中 scanner 服务丢失音乐源目录挂载的问题。
- 修正 `AppTests` 目标中 `native-scripts-test.sh` 未被声明为资源导致的 SPM 构建告警。

### 文档
- 补齐 `ADMIN_API_TOKEN` 在全部部署路径（Native、Docker 首次/日常、生产首次/日常
  升级、部署包）的配置说明；`release-upgrade` 在令牌缺失时 fail-closed 报错。
- 更新生产部署文档，明确扫描时宿主机路径与容器内 `/sources/keygen` 的对应关系。

## [0.0.4] — 2026-07-27

### 修复
- 修正 `GET /api/songs/:id/location` 的位置计算：改为使用与列表接口一致的
  `ROW_NUMBER() OVER (ORDER BY created_at DESC, id DESC)` 计算位置，避免
  SQLite 测试环境中直接比较绑定时间戳导致 index 偏移。

### 发布说明
- `v0.0.3` 已触发发布工作流，但在 Swift 测试阶段失败，未形成可用 Release 制品。
- `v0.0.4` 作为后续修复版本继续执行发布流程。

## [0.0.3] — 2026-07-27

### 新增
- GitHub Release 除 Docker 镜像外，新增轻量部署包
  `orzmusic-deploy-<version>.tar.gz`，生产机可不拉取完整仓库即可部署。
- 新增生产部署说明文档，明确部署包内容、首次部署、日常升级和回滚流程。
- 新增性能优化计划和任务拆分文档，便于后续按小粒度任务推进。

### 优化
- 优化初始加载和音频播放体验。
- 更新 OrzMusic 项目图标。
- 本机 ARM 主机默认使用 `linux/arm64` Docker 构建平台，避免 Apple Silicon 上
  amd64 模拟构建触发 Swift 依赖编译崩溃。
- Makefile 优先使用 PATH 中的 Docker CLI，提高不同本机 Docker 安装路径的兼容性。

### 修复
- 修正歌曲位置排序测试依赖随机 UUID 的问题，使用确定性 UUID 覆盖
  `createdAt DESC, id DESC` 次级排序，避免 Linux CI 偶发失败。
- 稳定播放状态图标显示，避免播放/暂停状态切换时图标表现不一致。

## [0.0.2] — 2026-07-23

### 修复
- 修正 Release workflow 的 GHCR 镜像名为全小写，避免 Docker buildx 拒绝 `ghcr.io/OrzGeeker/orzmusic`。

### 发布说明
- `v0.0.1` 已触发发布工作流但镜像构建阶段失败，未形成可用 Release 制品。
- `v0.0.2` 作为首个可用发布候选继续执行发布流程。

## [0.0.1] — 2026-07-23

### 新增
- 首次正式发布基础设施
- 版本单一来源：`VERSION` 文件 + `AppVersion` 结构（R01）
- 健康与版本接口：`GET /api/health`（R02）
- 镜像构建身份注入：`APP_VERSION` / `GIT_COMMIT` / `BUILD_TIME`（R03）
- Tag 发布工作流：推送 `vX.Y.Z` 标签自动构建、推送 GHCR、生成 Release（R04）
- 生产部署配置：`docker-compose.production.yml`（R05）
- 数据库备份命令：`make db-backup`（R06）
- 升级与回滚命令：`release-upgrade` / `release-rollback`（R07）
- 发布冒烟检查脚本：`release-smoke`（R08）
- 运维手册与演练计划（R09）

### 技术变更
- 迁移从 `swift:6.1-noble` 构建
- 运行时镜像基于 `swift:6.1-noble-slim`
- 正式镜像标签格式：`ghcr.io/<owner>/orzmusic:X.Y.Z`
