# LIC-04 · webAudio68 例外请求草稿

> ✅ **2026-12-11 已获批**（附条件）：Jürgen 回信 "Fine by me, however Benjamin Gerard is the author
> of the original sc68 code and you'll have to make sure that he is fine with it too."
> 原文见 [`approvals/webaudio68.md`](approvals/webaudio68.md)。不需要 12-25 的 ping，不用走博客/PR 兜底。
> 条件项 = LIC-03（[`sc68.md`](sc68.md)，[benjihan/zingzong#2](https://github.com/benjihan/zingzong/issues/2)），仍在等回复。

> 📤 2026-12-11：**已发出**（用户手动从邮箱发出）。渠道 **`info@wothke.ch`**。
> 上一版台账写"需 Bitbucket 账号或站内联系方式"是错的 —— 他主页 About 页公开了邮箱和邮政地址。

## 发送记录

| 项 | 值 |
|---|---|
| 日期 | 2026-12-11 |
| 收件人 | `info@wothke.ch` |
| 发件人 | `824219521@qq.com`（QQ 邮箱） |
| 主题 | `Request: App Store distribution exception for webAudio68 / sc68 2.2.1 (GPLv3 §7)` |
| 附件 | 未附 tarball 本体；正文内贴了 sha256 `82a8723a70e20214088a1bc676f7b71afa1d0aad4e5cda06f706dae3137b8864` |
| 回信去向 | `824219521@qq.com` |

⚠️ **QQ 邮箱发往境外个人邮箱有进垃圾箱的风险**（`qq.com` 域名信誉 + 无 SPF/DKIM 对齐问题）。
所以 12-25 的 ping 不要只发第二封邮件：先去博客评论区留一条简短评论，写明
"我 12 月 11 日从 QQ 邮箱（824219521@qq.com）发过一封许可请求，可能在垃圾箱里"，
并给出一个备用地址。

## 抬头信息

- **收件人**：Jürgen Wothke — `info@wothke.ch`
  （来源：<https://www.wothke.ch/home/?page_id=13> About 页，原文写作 `info[at]wothke.ch`；
  另有邮政地址 Dorfstrasse 49, 8542 Wiesendangen, Switzerland）
- **抄送**：无（不要抄 benjihan，两个请求各自独立，互不牵连）
- **信里包含**：完整的例外请求正文 + 上一级的「建议的许可条款文本」+ tarball 的 sha256
  （本体没附，他说要再发）

## 渠道核查（2026-12-11）

| 渠道 | 状态 | 结论 |
|---|---|---|
| 邮箱 `info@wothke.ch` | 域名 `wothke.ch` MX = `mail.wothke.ch`（hosttech.eu Postfix，587/465 可连），SPF 已配 | ✅ **首选**。本机出站 25 被 ISP 墙掉，不影响发送 |
| Bitbucket `wothke` 工作区 | 48 个公开仓库都在；`sc68-2.2.1` 的 **issues 关闭**，但 **pull request 通道开着** | 🟡 备选。可开一个只含 `LICENSING-REQUEST.md` 的 PR 当公共凭证 |
| 个人博客 <https://jwothke.wordpress.com> | 与 sc68 直接相关的文章 `an old player revisited`（2023-09-18，讲他 10 年后把 sc68 移植到 3.0 dev 版），**评论区开放** | 🟡 兜底。邮件 2 周无回信再在那里留一条简短的"已发邮件"评论 |
| GitHub `wothke` | 个人简介明写"GitHub 不能不用 2FA 了，我全搬去 Bitbucket" | ❌ 不要用 |

## 事实核查：他的代码到底在不在我们的二进制里

这决定 LIC-04 是"真阻塞"还是"形式问题"，写信前必须确认口径。

| 位置 | 结论 | 证据 |
|---|---|---|
| `emscripten/adapter.c`（他的 JS 桥） | ❌ 不进二进制 | `script/build-wasm.sh` 明确"排除 emscripten 目录下的 adapter.c" |
| `api68/` `file68/` `config*.h` 里的 `#ifdef EMSCRIPTEN` 改动 + `file68/replay.c`（他自己写的 replay in-memory 注册层） | ✅ **进二进制** | `script/build-native-libs.sh:521` 原生编译**带** `-DEMSCRIPTEN=1 -DEMSCRIPTEN_KEEPALIVE=`；`build_libsc68()` 遍历 `api68 emu68 file68 io68 unice68` 全部 `.c` |
| WASM（浏览器端） | ✅ 进二进制 | `script/build-wasm.sh:365` `-D EMSCRIPTEN` |

所以**不是形式问题**：iOS / Android / macOS 的 `libsc68.a` 里确实有 © 2014 Juergen Wothke 的代码
（我们靠他的 `#ifdef EMSCRIPTEN` 分支拿到"纯内存 I/O"，这在原生端同样是我们想要的）。
这也意味着"改回上游 pristine 2.2.1"不是半天工程 —— 原生构建目前依赖他的这条分支。

## 与 LIC-03 的口径差异（写信时必须区分）

- LIC-03 求的是 sc68 主体（© Benjamin Gerard）；我们改过，要主动给 diff。
- LIC-04 求的是**他那一层**：emscripten 适配 + replay 内存注册层。这一层我们也改过（多平台构建、
  去 htdocs），所以同样要主动说明改动并提供 diff。
- 两封信各自独立：他拒绝不影响 benjihan；他同意也不代表 benjihan 同意。

---

```
Hello Jürgen,

I maintain OrzMusic (https://github.com/OrzGeeker/OrzMusic), an open-source
chip-tune player: a Swift/Vapor server plus Apple, Android and Web clients. The
decode engine is our own SDK, OrzAudioCore
(https://github.com/OrzGeeker/OrzAudioCore, tag v1.6.0), which links sc68 for
Atari ST playback so that .sc68 files decode on the device instead of on the
server.

We vendor the Atari player from your webAudio68 tree — we keep it as
`sc68-webaudio68-2.2.1-orz` in our source fetch script, pinned by SHA-256, and
your README ships verbatim in our in-app license screen as
`sc68-README-GPL3.txt`, credited to you and to Benjamin Gerard.

Two things to be upfront about:

1. We do use the code, not just the idea. Our native iOS / Android / macOS
   builds compile your `#ifdef EMSCRIPTEN` paths (we define EMSCRIPTEN and an
   empty EMSCRIPTEN_KEEPALIVE) and your `file68/replay.c`, because the
   in-memory-only I/O and the inlined replay registration are exactly what a
   sandboxed mobile library needs. `emscripten/adapter.c` is not compiled.
2. Our copy is derived from an older webAudio68 drop (it predates your 3.x
   SNDH work), trimmed for library use: no browser demo assets, no
   sc68_adapter.js, no adapter.c. Our own additions are small — a
   max-playtime override in api68.c, a rebuilt rsc68 stub, and the native
   build defines. The exact tarball we ship is public and pinned by SHA-256
   (82a8723a70e20214088a1bc676f7b71afa1d0aad4e5cda06f706dae3137b8864), and I
   will export whatever diff you want against a tag you name.

Why I am writing: I would like to ship the client on the Apple App Store and
Google Play. Apple's terms (code signing, DRM, device limits) are widely
considered "additional restrictions" that GPLv3 does not allow, and GPLv3 §6
(Installation Information) cannot be satisfied on iOS at all: the user cannot
replace the library inside a signed bundle. So today the store build cannot
include sc68 and .sc68 files have to be decoded on our server — losing seek,
first-frame latency and offline playback.

I am asking for a narrow, written additional permission under GPLv3 §7 — not a
change to your license for anyone else:

  - scope: conveying the *binary* of an application that links this code
    through the Apple App Store, Google Play or the Microsoft Store,
    notwithstanding GPLv3 sections 6 and 11;
  - conditions: the complete corresponding source (including our changes and
    yours) stays available under GPLv3 to every recipient; all copyright
    notices and license texts are preserved and shown in the app's
    "Licenses / 开源许可" screen; the permission allows no relicensing and
    grants nothing for binaries distributed outside those stores.

Proposed wording is at the bottom of this mail — please reword it however you
like; a one-line confirmation in your reply is enough for us.

If you would rather not, that is genuinely fine: say so and I will stop using
this tree and re-vendor the pristine sc68 2.2.1 from sc68.atari.org, leaving
you out of it entirely. I am asking first because your port is the reason this
player works on mobile at all.

I have also written to Benjamin Gerard separately about the sc68 core
(https://github.com/benjihan/zingzong/issues/2) — the two requests are
independent, and nothing in one depends on the other.

Thank you for webAudio68 — the in-memory replay registration is a small piece
of code that saved us a lot of filesystem plumbing.

Best regards,
<你的名字>
OrzMusic — https://github.com/OrzGeeker/OrzMusic
OrzAudioCore — https://github.com/OrzGeeker/OrzAudioCore

--- proposed wording (yours to change) ---

Additional permission under GNU GPL version 3 section 7

If you convey a binary of this Program as part of an application distributed
through the Apple App Store, Google Play, or the Microsoft Store, the licensors
of this Program grant you an additional permission to do so, notwithstanding
GPLv3 sections 6 and 11, provided that:

(a) the complete corresponding source code of this Program — including any
    modifications you made — is made available under GPLv3 to every recipient
    of that binary;
(b) all copyright notices, license texts and attribution are preserved in the
    application and shown in an in-app "Licenses / 开源许可" screen;
(c) this permission is limited to distribution through the stores listed
    above. It does not permit relicensing this Program under any other terms,
    and it grants nothing for binaries distributed outside those stores.
```

---

## 发送前自查

- [x] 换真实署名 —— 2026-12-11 已发出
- [ ] 附 `sc68-webaudio68-2.2.1-orz.tar.gz`（sha256 `82a8723a…b8864`），**不要**附对 Bitbucket
      master 的 diff：master 已经比我们的基线新（含他的 3.x SNDH 检测），那份 diff 会有九成是
      "我们缺他的新代码"，反而像在含糊。要 diff 就等他说起点/tag
- [ ] 附上 `SDK/Web/licenses/sc68-README-GPL3.txt`，证明署名已落地
- [ ] 发件邮箱用可回复的常用地址（他回信可能只回一句 "sure, go ahead"）
- [ ] 发出后：更新台账 LIC-04 → 📤；2 周无回复去博客文章留评论；6 周记"无回复"

## 三种回复的处理

| 回复 | 动作 |
|---|---|
| ✅ 同意（邮件一句也算） | ✅ 已发生：`approvals/webaudio68.md`；APP-01 的 sc68 阻塞只剩 LIC-03 |
| ❌ 拒绝 | 走"重新 vendor 上游 pristine 2.2.1"：需要补原生端的内存 I/O 与 replay 注册（他这层要重写），并重跑 conformance；在台账记原因与日期 |
| 💬 反问 | 立刻能给的：diff、版本 `2.2.1`、静态链接、分发渠道、我们的许可证、如何署名 |
