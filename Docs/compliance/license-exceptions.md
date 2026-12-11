# GPL 例外请求（进行中）

目标：让 `sidplayfp`（sid）、`asap`（sap）、`sc68`（sc68）三个 GPL 解码器可以随 iOS / macOS
客户端二进制进 App Store，**不砍格式、不改架构**。

思路：GPLv3 §7（GPLv2 对应 §4 之后）允许版权持有人**追加额外许可**。请求一份
"仅限应用商店分发的书面额外许可"，不需要他们改仓库许可证，也不需要他们公开对第三方的承诺。

## 请求台账

| ID | 上游 | 版本 | 许可证 | 渠道 | 状态 | 发出 | 跟进 |
|---|---|---|---|---|---|---|---|
| LIC-01 | `libsidplayfp` | 3.0.2 | GPL-2.0-or-later | GitHub issue [libsidplayfp#289](https://github.com/libsidplayfp/libsidplayfp/issues/289) | 📤 已发，等回复 | 2026-12-02 | 2 周无回复 → 在 issue 里礼貌 ping；6 周仍无 → 记为无回复 |
| LIC-02 | `asap` | 8.0.0 | GPL-2.0-or-later | GitHub issue [pfusik/asap#5](https://github.com/pfusik/asap/issues/5) | 📤 已发，等回复 | 2026-12-02 | 同上 |
| LIC-03 | `sc68` | 2.2.1（vendored，含本地改动） | GPL-3.0-or-later | GitHub issue [benjihan/zingzong#2](https://github.com/benjihan/zingzong/issues/2)（sc68 无官方仓库，选了他维护、README 引用 sc68、且有过许可讨论的仓库） | 📤 已发，等回复 | 2026-12-03 | 2 周 ping；6 周记无回复 |
| LIC-04 | **webAudio68 包装层** | 同 LIC-03 的源码树 | GPL-3.0-or-later | 邮件 `info@wothke.ch`，发件人 `824219521@qq.com`（[About 页](https://www.wothke.ch/home/?page_id=13)公开；备选：Bitbucket `wothke/sc68-2.2.1` 的 PR 通道、[博客文章](https://jwothke.wordpress.com/2023/09/18/an-old-player-revisited/)评论区） | 📤 已发，等回复 | 2026-12-11 | 2026-12-25 ping（先去博客留评论，**顺带写明是从 QQ 邮箱发的、可能进垃圾箱**）；2027-01-22 记无回复 |

草稿：[`license-exceptions/webaudio68.md`](license-exceptions/webaudio68.md)

状态取值：📝 待发 / 📤 已发 / 💬 有回复 / ✅ 获批 / ❌ 拒绝 / ⏳ 超时无回复。

**2026-12-03 发现：sc68 要两个作者。** 我们 vendored 的是 `sc68-webaudio68-2.2.1-orz`，
即 **Juergen Wothke 的 webAudio68**（GPL-3.0+，© 2014）裁剪版 + 原始 sc68（© Benjamin
Gerard）。只拿到 benjihan 的许可不够 —— 除非改回上游 pristine 2.2.1 重新 vendor
（我们的 wrapper 已经是内存输入，理论可行，需半天工程 + 重新跑 conformance）。

**渠道选择**：优先 GitHub issue —— 公开、可追踪、不需要对方邮箱，而且对方在 issue 里的一句
确认就是书面许可，链接直接留在台账里。只有没有官方 GitHub 仓库的（sc68）才退回工单/邮件。

**2026-12-11 更正：LIC-04 是有渠道的。** 之前记的"需 Bitbucket 账号或站内联系方式"是错的 ——
Wothke 主页 About 页公开了邮箱 `info@wothke.ch`（域 `wothke.ch` MX 正常、SPF 已配）。

**同时更正一个更要紧的事实：LIC-04 不是形式问题。** `script/build-native-libs.sh:521` 的原生构建
带 `-DEMSCRIPTEN=1 -DEMSCRIPTEN_KEEPALIVE=`，`build_libsc68()` 编译 `api68 emu68 file68 io68 unice68`
全部 `.c`，所以他的 `#ifdef EMSCRIPTEN` 改动和 `file68/replay.c` **确实在 iOS/Android/macOS 的
`libsc68.a` 里**（只有 `emscripten/adapter.c` 被排除）。结论：这条不拿到许可，sc68 依然过不了
商店分发；"改回 pristine 2.2.1"也因此不是半天工程 —— 原生端目前依赖他的内存 I/O 分支。

原稿保留在 `license-exceptions/`（LIC-01/02 的内容与 issue 正文一致，作为存档；
LIC-03 仍可照 [`sc68.md`](license-exceptions/sc68.md) 去 SourceForge 提工单）。

### 怎么看回复（跟踪方式）

```bash
# 状态 + 最新评论（没回复时 comments 为空数组）
gh issue view 289 --repo libsidplayfp/libsidplayfp --json state,comments \
  --jq '{state, comments: [.comments[] | {author: .author.login, at: .createdAt, body: (.body[0:400])}]}'
gh issue view 5 --repo pfusik/asap --json state,comments \
  --jq '{state, comments: [.comments[] | {author: .author.login, at: .createdAt, body: (.body[0:400])}]}'
```

每次有回信**立刻**做三件事：更新本表 → 把回复原文（或评论链接）存进
`license-exceptions/approvals/<project>.md` → 同步 `Docs/licensing.md` 与两端
`THIRD_PARTY_NOTICES.md` 的 GPL 小节。

## 建议的许可条款文本（随信附上，供他们直接采用或改写）

> **Additional permission under GNU GPL version 3 section 7**
>
> If you convey a binary of this Program as part of an application distributed
> through the Apple App Store, Google Play, or the Microsoft Store, the
> licensors of this Program grant you an additional permission to do so,
> notwithstanding GPLv3 sections 6 and 11, provided that:
>
> (a) the complete corresponding source code of this Program — including any
>     modifications you made — is made available under GPLv3 to every recipient
>     of that binary;
> (b) all copyright notices, license texts and attribution are preserved in the
>     application and shown in an in-app "Licenses / 开源许可" screen;
> (c) this permission is limited to distribution through the stores listed
>     above. It does not permit relicensing this Program under any other terms,
>     and it grants nothing for binaries distributed outside those stores.

要点：

- 只覆盖"商店分发的二进制"，不覆盖改名/relicense
- 条件是我们继续履行 GPL（源码、声明、署名），不是豁免 GPL
- 他们可以用邮件书面确认，不必动仓库里的 `COPYING`

## 回复怎么处理

| 结果 | 动作 |
|---|---|
| ✅ 书面同意（issue 回复也算） | 截图/复制回复到 `license-exceptions/approvals/<project>.md`，并记下 issue URL 与评论链接；同步到 `Docs/licensing.md`、`clients/apple/THIRD_PARTY_NOTICES.md`、`clients/android/THIRD_PARTY_NOTICES.md` 的 GPL 小节；在 APP-01 里划掉对应格式的阻塞 |
| ✅ 但要求特定措辞 | 按他们的措辞落盘，不要自己改写 |
| ❌ 拒绝（坚持 GPLv3） | **不走服务端兜底**（产品决定：不为了过审牺牲原生播放）。改走两条工程路线之一：① 从上游 pristine 2.2.1 重新 vendor，把授权面缩到单个作者；② 用 Musashi+ayumi 重写 replay 层。先在台账里记原因与日期 |
| ⏳ 超时 | 记为"无回复"，按拒绝处理；后续如果有版本升级可以再问一次 |
| 💬 反问细节 | 回信要能立刻给：链接、版本、链接方式（静态）、补丁 diff、分发渠道、我们的许可证 |

## 结果组合下客户端的样子

SC68 需要 **LIC-03 与 LIC-04 同时**获批（两者任一被拒 → sc68 走服务端）。SID / SAP 各自独立。

| 结果 | 客户端原生 | 走服务端 |
|---|---|---|
| 3 个全批准（sid + sap + sc68 的两个作者） | 23 个格式 | 无 |
| 只批 sid | 23 − sap/sc68 | sap、sc68 |
| 批了 LIC-03 但 LIC-04 被拒 | 仍是 23 − sap/sc68 | sap、sc68 |
| 全拒绝 | 20 个格式 | sid、sap、sc68（或按 [替代库调研](../compliance/apple.md) 换 SAP） |

**在等回复期间不要动架构**：`store` profile 的方案已经写清楚，随时可以启动，不必提前付代价。
