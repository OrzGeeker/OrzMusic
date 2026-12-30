# Web 合规清单

线上实例：`https://music.jokerhub.cn`（服务端 0.2.0）。这一端没有商店审核，但**分发 GPL 二进制**和**备案号展示**是硬性法规义务。

## 总览

| ID | 事项 | 状态 | 阻塞 |
|---|---|---|---|
| WEB-01 | 服务端版本已在生产（0.2.0） | ✅ | — |
| WEB-02 | `/license` 许可与对应源码页 | ✅ 2026-12-30 | — |
| WEB-03 | `/privacy` 隐私政策页 | ✅ 2026-12-30（文案已提升为三端共用） | I-03 只剩生产域名确认 |
| WEB-04 | 页脚/侧栏入口（许可、隐私、源码） | ✅ 2026-12-30（侧栏底部 `legal-links`） | — |
| WEB-05 | 备案号展示（占位，可缺省） | 🟡 **占位已落地**，等备案号 | I-01 / I-02 |
| WEB-06 | 播放列表写保护 | ⬜ | — |
| WEB-07 | 反向代理 HSTS + 80→443 | ⬜ | — |
| WEB-08 | 限流 | ⬜ | — |
| WEB-09 | robots / sitemap / OG 卡片 | ⬜ | — |

---

## WEB-02 `/license` 许可与对应源码页

**现状（2026-12-30）**：✅ 已实现 `/license`（`LegalController` + `Resources/Legal/`，由 `script/sync-legal.sh` 同步）。原状：`https://music.jokerhub.cn/license` → 404。而 `Resources/Public/audio/orz_audio.wasm`（2.8 MB）是 full profile，GPL-3.0-or-later，**每个访客浏览器都会下载**——这构成分发，GPLv3 §6 的对应源码提供义务现在就已经生效。

**要做**
1. 新增路由 `/license`，页面内容：
   - 一句话说明：本播放器的解码核心以 GPL-3.0-or-later 分发
   - 对应源码：`https://github.com/OrzGeeker/OrzMusic/tree/<tag>` + `OrzAudioCore` tag（`audio-core-sdk.lock.json` 里有版本）
   - 许可证全文：直接读仓库根/`clients/android/LICENSE`（GPLv3 全文），渲染成 `<pre>`，不要手抄
   - 第三方组件表：由 `clients/apple/THIRD_PARTY_NOTICES.md` 同源生成
2. 版本号取 `AppVersion.current`，链接里的 tag 用 `v<version>`

**验收**：`curl -s https://<host>/license | grep -q "GNU GENERAL PUBLIC LICENSE"`；页面上的源码 tag 与 `VERSION` 一致。

**依赖**：无。

---

## WEB-03 `/privacy` 隐私政策页

**现状（2026-12-30）**：✅ 已上线到 `https://music.jokerhub.cn/privacy`。文案已提升为三端共用
`Docs/compliance/privacy-policy.md`（并同步到 `Resources/Legal/privacy-policy.md`，`script/sync-legal.sh`）。

**要做**
1. 把 `clients/android/store/privacy-policy.md` 提升为**三端共用的唯一来源**（建议移到 `Docs/compliance/privacy-policy.md`，其余端引用它）
2. 新增路由 `/privacy` 渲染同一份内容
3. 内容必须覆盖：收集什么（无账号；服务端日志含 IP/UA）、曲目 ID 与搜索词会发往服务器、无广告/无分析 SDK、Cookie 使用情况、联系方式、变更日期

**验收**：页面可访问、与 Android 端提交的 URL 内容一致（同一份文件）。

**依赖**：I-03 只是"托管到公网"这一步，代码不依赖它。

---

## WEB-04 页脚/侧栏入口

**现状**：前端**没有任何页脚**，也没有"关于/许可/隐私"入口。

**状态（2026-12-30）**：✅ 侧栏底部加了固定 `.legal-links`（许可与源码 / 隐私政策）；备案号块 `site-legal` 仍由环境变量控制。
原计划：在侧栏底部（`.sidebar` 是 `overflow:auto`，追加在 `nav` 后）加一块 `site-legal`，包含：
- 许可 → `/license`
- 隐私 → `/privacy`
- 源码 → GitHub tag 链接

**验收**：桌面 + 移动抽屉都能看到；不影响曲目列表高度（侧栏独立滚动）。

---

## WEB-05 备案号展示（**占位已落地，缺省不影响现有内容**）

**状态**：🟡 占位已实现（`Sources/App/SiteCompliance.swift` + `player.leaf` 侧栏底部），
只差真实备案号。法规要求首页展示 ICP 备案号并链接 `beian.miit.gov.cn`；备案完成 30 日内还需展示公安备案号。

**已实现的行为**
- 未配置 → 整块 `site-legal` **不输出**，`curl / | grep -c site-legal` = 0，页面与接入前一致
- 只配 ICP → 只出现备案号一行（值做 `trim`）
- 空白串（`"   "`）按"未配置"处理，不会渲染出空链接
- 测试：`Tests/AppTests/SiteComplianceTests.swift`（5 例）
- 部署说明：`Docs/deployment.md` 的「站点合规信息（可选）」小节

**约定（占位方案）**
- 环境变量，全部可缺省：

  | 变量 | 含义 | 缺省 |
  |---|---|---|
  | `ICP_FILING_NUMBER` | 例如 `京ICP备12345678号-1` | 空 → 不渲染该行 |
  | `POLICE_FILING_NUMBER` | 例如 `京公网安备 11010802012345号` | 空 → 不渲染该行 |
  | `SOURCE_CODE_URL` | 例如 `https://github.com/OrzGeeker/OrzMusic/tree/v0.1.2` | 空 → 不渲染该行 |

- 渲染规则：**任一为空 → 对应的整行不输出**（服务端 Leaf `#if`，不是 CSS 隐藏）。三项全空 → 整个 `site-legal` 块不存在，页面与现在**完全一致**。
- 代码位置：`Sources/App/SiteCompliance.swift`；`FrontendController` 注入 context。
- 备案号行渲染为 `<a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener">`。

**已验收（2026-12-02，本地 `:8099`）**

| 场景 | 结果 |
|---|---|
| 三项都不设 | `grep -c site-legal` = 0、`grep -c "ICP备"` = 0，页面 200 / 19482 B，与改动前一致 |
| 三项都设 | 侧栏出现 `site-legal` 块：备案号 → `beian.miit.gov.cn`、公安备案号 → `beian.mps.gov.cn`、「对应源码」 |
| 只设 ICP（带首尾空格） | 只渲染备案号一行，值已 trim |

**依赖**：I-01 / I-02 只影响"显示什么"，不影响开发。

---

## WEB-06 播放列表写保护

**现状**：`PlaylistController` 全部路由无鉴权（`Sources/App/Controllers/PlaylistController.swift:6`），且**无用户隔离**——公网任何人都能创建/改/删全局播放列表、清空别人的内容。

**要做**（二选一，建议 A）
- A. 写操作（POST/PUT/DELETE）挂 `AdminAPITokenMiddleware`，读操作保持公开
- B. 在 UI 明确"公开共享"，接受任意访客可编辑

**验收**：不带 token 的 `POST /api/playlists` 返回 401；`GET /api/playlists` 仍 200。

---

## WEB-07 反向代理 HSTS + 80→443

**现状**：`https://` 正常（HTTP/2），**无 `Strict-Transport-Security`**；`http://music.jokerhub.cn` 直接连接失败（未监听 80，也没有 301）。

**要做**：反向代理（nginx/Caddy，配置不在本仓库）加 80→443 301、`Strict-Transport-Security: max-age=31536000; includeSubDomains`。若用 Caddy 则默认自带，只需确认。

**验收**：`curl -sI http://<host> | head -1` = `301`；`curl -sI https://<host> | grep -i strict-transport` 有值。

---

## WEB-08 限流

**现状**：无。`/api/songs` 分页、`/api/songs/:id/stream` 转码都是可被打的量（转码会占 CPU 且落缓存盘）。

**要做**：按 IP 的令牌桶（Vapor 中间件或反代层），至少覆盖 `/api/songs/*/stream`、`/api/playlists` 写操作。给出 429。

**验收**：连打 100 次 stream 出现 429；正常播放不受影响。

---

## WEB-09 robots / sitemap / OG 卡片

**现状**：无 `robots.txt`、无 `sitemap.xml`、无 `og:` / `twitter:` 元信息。

**要做**：纯 SEO/分享体验，非合规硬性。`robots.txt` 允许抓 `/`，屏蔽 `/api/admin`、`/api/diagnostics`。

**验收**：`curl -s /robots.txt` 200 且不含 admin 路径放行。
