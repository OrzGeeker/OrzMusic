# 外链独立播放器与分享（issue #19）

目标：把「分享一首芯片音乐」做成**不依赖主播放器状态**的独立链接，能被站外直接打开、
被平台抓成卡片、被别人 `<iframe>` 嵌进自己的页面。

## 结论先行

| 诉求 | 能做到什么 | 依据 |
|---|---|---|
| 分享链接能播 | ✅ `/s/:id` 独立页，复用 `player.js` 的 `OrzAudioPlayer` | 已实现 |
| 网页嵌入播放 | ✅ `/embed/:id` + `<iframe>` 片段（页面内可一键复制） | 已实现 |
| 平台卡片 | ✅ OG + Twitter `summary_large_image`（标题/艺术家/格式/时长/音频） | 已实现 |
| 平台专用分享按钮 | ❌ **不做**（2026-12-13 移除「分享到 X」） | 没有平台支持站内播放，专用按钮只省一次粘贴，还暗示了做不到的能力 |
| **X 上直接内嵌播放** | ❌ **做不到** | X 的 Player Card 文档已下线，见下 |

### 为什么没有「分享到 X」按钮

原来有一个 X intent 按钮。2026-12-13 删掉了，理由：

- 没有任何平台能站内播放，X 也不例外 —— 按钮的收益只有「省一次粘贴」；
- 只给一家平台开按钮，等于暗示「只有 X 有特殊支持」，反而误导；
- `复制链接` + `navigator.share` 系统分享 + `复制嵌入代码` 已经覆盖全部场景
  （桌面端没有系统分享时，贴链接和贴到任何地方等价）。

想加回某个平台时先问：这个平台能给用户什么别处拿不到的东西？拿不出来就别加。

### X Player Card 为什么放弃

legacy 文档地址 `developer.x.com/en/docs/x-for-websites/cards/overview/player-card`
现在 307 跳到 `docs.x.com` 首页，`docs.x.com/llms.txt` 里已没有任何 "card" 条目。
也就是说 `twitter:player` 这套 iframe 卡片协议已经不作为受支持能力存在，
写了也不保证渲染。所以本方案**只输出 `summary_large_image`**，
点开是「大图卡片 + 外链」，真正的内嵌播放走我们自己的 `<iframe>`。

## 实现

| 文件 | 作用 |
|---|---|
| `Sources/App/Controllers/ShareController.swift` | `/s/:id` 与 `/embed/:id`，服务端算好标题/描述/绝对地址/MIME |
| `Resources/Views/share.leaf` | 分享页与嵌入页共用的模板（`isEmbed` 区分） |
| `Resources/Public/audio/share.js` | 播放/拖动/模式切换/复制链接/复制嵌入代码/系统分享 |
| — | 三个动作（复制链接 / 复制嵌入代码 / 分享…）放在页头品牌行右侧，页面**不展示**嵌入代码本身：普通听众不需要读 `<iframe>`，需要的人点一下就在剪贴板里。
| `Resources/Public/audio/share.css` | 独立样式，**不加载 app.css**（那套是主播放器外壳） |
| `Resources/Public/brand/orz-og-1200x630.{svg,png}` | 1.91:1 社交卡片图。改图只动 SVG，再跑 `rsvg-convert -w 1200 -h 630 Resources/Public/brand/orz-og-1200x630.svg -o Resources/Public/brand/orz-og-1200x630.png` |
| `Resources/Views/player.leaf` + `app.js` | 播放坞「正在播放」右侧的复制短链按钮 |
| `Tests/AppTests/SharePageTests.swift` | 路由、OG 元数据、嵌入标记、404、基址回退、格式化 |

### 播放策略复用

`share.js` 只 `fetch /api/songs/:id` 然后 `new OrzAudioPlayer()`，**不复制任何解码逻辑**：
directFile 走 `<audio>`、wasmDecode 走 Worker+WASM、serverDecode 走 `/stream`，
和主播放页完全同一条路径。改解码器不需要动分享页。

### og:audio 指向哪个地址

按 `playStrategy` 决定，而不是一律给 raw：

| 策略 | `og:audio` | 理由 |
|---|---|---|
| `directFile`（mp3/ogg/flac/m4a/aac/wav） | `/api/songs/:id/raw`，MIME 按格式给 | 原件浏览器就能放 |
| `wasmDecode` / `serverDecode`（xm/sid/sc68/…） | `/api/songs/:id/stream`，`audio/wav` | 原件不可播，给服务端解码流 |

### 播放模式（2026-12-13 追加）

单曲页面没有队列，所以分享页只有两种模式，和主播放器的四模式不是一套：

| 模式 | 链接 | 播完一首 |
|---|---|---|
| `once`（默认） | `/s/:id` | 停止，需要再点一次 |
| `loop` | `/s/:id?mode=loop` | 重播同一首 |

- **分享时可以带默认模式**：主播放器「复制分享链接」在「单曲循环」下会输出
  `?mode=loop`，其余模式按 `once`（列表循环/随机在单曲页面没有意义）。
- **卡片里能切换**：`/s/` 与 `/embed/` 都有模式按钮，切换后会同步更新地址栏
  （`history.replaceState`）、复制链接和嵌入代码。
- `canonical` / `og:url` 永远不带 `?mode=`：内容相同，别让抓取器当成两个页面。

### 站点基址

`og:url` / `og:image` / `og:audio` 必须是绝对地址。取值顺序：

1. 环境变量 `PUBLIC_BASE_URL`（反代后面 Host 不是对外域名时**必须配**）；
2. 否则用 `X-Forwarded-Proto` + `Host` 头推导（只适合本地/自建）。

## 验收记录

- 2026-12-13 浏览器实测：directFile（OGG）与 wasmDecode（MOD）两条策略均能播放、拖进度、
  复制链接/嵌入代码。验证方式：把 `Resources/Public/audio` 与真实音频摆成静态站，
  `/s/<id>/` 与 `/api/songs/<id>` 各放一份文件即可，不需要数据库。
- issue #19 已关闭。

## 踩过的坑

- **`hidden` 属性对 SVG `<path>` 无效**：`[hidden]{display:none}` 来自 UA 样式表，只作用于
  HTML 元素，SVG 子元素照常渲染，结果是播放三角形和暂停条叠在一起。播放态必须用类
  （`.share-play.is-playing`）+ CSS `display` 切换，`Tests/Browser/share-page.test.mjs` 已钉住。
- **别用普通 JS 对象 mock 图标元素**：在假对象上设 `.hidden=true` 永远"成功"，
  这种测试掩盖了真实 SVG 的渲染规则。
- **X 之外**：Telegram/Discord/微信 走同一套 OG，不需要额外工作；
  如果以后要做 "音频消息" 类卡片，得逐平台确认，不能假设通用。
