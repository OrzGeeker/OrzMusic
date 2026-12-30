# GPL 例外请求（进行中）

目标：让 `sidplayfp`（sid）、`asap`（sap）、`sc68`（sc68）三个 GPL 解码器可以随 iOS / macOS
客户端二进制进 App Store，**不砍格式、不改架构**。

思路：GPLv3 §7（GPLv2 对应 §4 之后）允许版权持有人**追加额外许可**。请求一份
"仅限应用商店分发的书面额外许可"，不需要他们改仓库许可证，也不需要他们公开对第三方的承诺。

## 请求台账

| ID | 上游 | 版本 | 许可证 | 渠道 | 状态 | 发出 | 跟进 |
|---|---|---|---|---|---|---|---|
| LIC-01 | `libsidplayfp` | 3.0.2 | GPL-2.0-or-later | GitHub issue [libsidplayfp#289](https://github.com/libsidplayfp/libsidplayfp/issues/289) | 📤 已发 + **2026-12-25 ping 已发**，等回复 | 2026-12-02（ping 12-25） | **2027-01-13** 满 6 周仍无回 → 记无回复 |
| LIC-02 | `asap` | 8.0.1（已升级） | GPL-2.0-or-later | GitHub issue [pfusik/asap#5](https://github.com/pfusik/asap/issues/5) | ✅ **获批**（2026-12-28，"Your request looks reasonable, so 'yes'"） | 2026-12-02（ping 12-25，回复 12-28） | 已关闭；按他要求 **用 ASAP 8.0.1**（2026-12-30 随 OrzAudioCore 1.6.1 升级并锁定），且考虑日后改 MIT；原文见 [`approvals/asap.md`](license-exceptions/approvals/asap.md) |
| LIC-03 | `sc68` | 2.2.1（vendored，含本地改动） | GPL-3.0-or-later | ① **请 Jürgen 转交**（他与 Benjamin 通路活，见下）② GitHub issue [benjihan/zingzong#2](https://github.com/benjihan/zingzong/issues/2)（书面凭证，仓库 2023 后停更）／~~邮件 `benjihan@users.sourceforge.net`~~ **已退信** | 📤 已发 + **2026-12-25 两处 ping 均发**（pngtopi1#2 nudge + zingzong#2 ping） | pngtopi1#2 2026-12-15；zingzong#2 2026-12-03；邮件 2026-12-11（退信）；转交 2026-12-14（12-15 答复）；ping 2026-12-25 | **2027-01-22** 仍无回 → 记无回复（不再发第三封） |
| LIC-04 | **webAudio68 包装层** | 同 LIC-03 的源码树 | GPL-3.0-or-later | 邮件 `info@wothke.ch`，发件人 `824219521@qq.com`（[About 页](https://www.wothke.ch/home/?page_id=13)公开） | ✅ **获批**（2026-12-11，附条件：Benjamin 也要同意） | 2026-12-11 | 回信原文见 [`license-exceptions/approvals/webaudio68.md`](license-exceptions/approvals/webaudio68.md)；同日已回信答谢，本条**已关闭**，无后续跟进 |

草稿：[`license-exceptions/webaudio68.md`](license-exceptions/webaudio68.md)

### 2026-12-14：LIC-03 邮件通道确认退信

QQ 邮箱发送状态显示 **「投递失败，已退信」（2026-12-11 22:31）**，收件服务器直接退回 —— 
`@users.sourceforge.net` 别名只在账号启用转发时才投递，他这条没启用或已失效。

同时排除了备选地址：`sc68.atari.org` 上公布的 `ben@sashipa.com` / `sc68@sashipa.com`
已随 **`sashipa.com` NXDOMAIN** 一并失效；他 GitHub 提交里的作者邮箱全是
`benjihan@users.noreply.github.com`（隐私别名），拿不到真实地址。

SourceForge 项目本身仍是活的（`/rest/p/sc68` 200），但 `/tickets` 与 `/mailing-lists`
都是 404 —— 项目内没有工单系统也没有邮件列表，**唯一入口就是作者邮箱**。

因此 LIC-03 改为：① 请 **Jürgen Wothke 转交**（他 12-11 的回信抄送了 Benjamin，
通路是活的；他已同意自己那一层，转一句话成本极低），② GitHub issue 作书面凭证。
转交请求稿见 [`license-exceptions/sc68.md`](license-exceptions/sc68.md#转交请求稿2026-12-14-已发出收件人-jürgen)；
**2026-12-14 已发出**（`info@wothke.ch`，回复 12-11 那封信保留上下文）。
**2026-12-15 Jürgen 答复**：他也很久没联系 Ben，**没有别的可用地址**，建议走 GitHub 上他最近有提交的仓库。
→ 改走 GitHub 兜底。**2026-12-15 已在 `benjihan/pngtopi1` 发出 issue**：
<https://github.com/benjihan/pngtopi1/issues/2>（选它是因为 2025-11 他在那个仓库 10 小时内
回过 user issue，是全部仓库里唯一有响应证据的）。草稿与依据见
[`license-exceptions/sc68.md`](license-exceptions/sc68.md#github-兜底稿-2026-12-15-已发出--pngtopi12)。
⚠️ 12-18 那条 ping **不能再说「已发邮件」**：对方根本没收到，措辞已改成「邮件退信，只剩此渠道」。

### 2026-12-28：LIC-02（asap）获批 ✅

pfusik 在 [asap#5](https://github.com/pfusik/asap/issues/5) 回复并关闭 issue：
*"Your request looks reasonable, so 'yes'."* —— 另外提到他考虑把 ASAP 也改成 MIT（像 RECOIL），
并说 **"please use ASAP 8.0.1"**（当时为 8.0.0；已于 2026-12-30 升级到 8.0.1，随 OrzAudioCore 1.6.1 发布并锁定消费）。
原文存 [`license-exceptions/approvals/asap.md`](license-exceptions/approvals/asap.md)。

当前许可状态：LIC-02 ✅、LIC-04 ✅；**LIC-01（libsidplayfp）与 LIC-03（sc68）仍等回复**
（LIC-01 截止 2027-01-13，LIC-03 截止 2027-01-22）。iOS 已决定按方案 B 上架（不再被许可阻塞）。

### 2026-12-25 巡检：三条超期 ping 与 pngtopi1 nudge 已补发

12-16 / 12-18 / 12-22 三个跟进日期都漏掉了（用户 12-25 才回头查），当天补齐：

| 目标 | 动作 | 链接 |
|---|---|---|
| libsidplayfp#289 | ping（含「可按你 #59 的偏好转 Discussions」） | [#289 comment](https://github.com/libsidplayfp/libsidplayfp/issues/289#issuecomment-8058844684) |
| asap#5 | ping | [#5 comment](https://github.com/pfusik/asap/issues/5#issuecomment-8058845822) |
| benjihan/zingzong#2 | ping（说明邮件退信 + 指向 pngtopi1#2） | [#2 comment](https://github.com/benjihan/zingzong/issues/2#issuecomment-8058847990) |
| benjihan/pngtopi1#2 | nudge（只一次） | [#2 comment](https://github.com/benjihan/pngtopi1/issues/2#issuecomment-8058849488) |

发之前的状态：四条 issue 全部 OPEN、零回复（LIC-01/02 已等 23 天、zingzong 22 天、pngtopi1 10 天）。
对方活跃度：libsidplayfp **2026-12-24 还在推提交**（23 个 open issue），asap 11-26，pngtopi1 2025-11 ——
所以 LIC-01 的 ping 时机最好。

**后续只有截止日，没有新动作**：LIC-01/02 到 **2027-01-13**（满 6 周）仍无回 → 记无回复；
LIC-03 到 **2027-01-22** 仍无回 → 记无回复。三条都不再发第三封。

### 2026-12-14 巡检：ping 稿已备好

三条 issue 仍零回复（LIC-01/02 满 12 天、LIC-03 满 11 天）。跟进文本已写进各自的
`license-exceptions/<project>.md`，**到期复制粘贴即可**，不要再临场组织措辞：

| 到期日 | 目标 | 稿件位置 |
|---|---|---|
| 2026-12-16 | libsidplayfp#289（含「按你 #59 的偏好可转 Discussions」一句） | [`license-exceptions/libsidplayfp.md`](license-exceptions/libsidplayfp.md#跟进-ping-稿2026-12-16-起可发) |
| 2026-12-16 | asap#5 | [`license-exceptions/asap.md`](license-exceptions/asap.md#跟进-ping-稿2026-12-16-起可发) |
| 2026-12-18 | zingzong#2（说明已于 12-11 发邮件 + Jürgen 已同意他那一层） | [`license-exceptions/sc68.md`](license-exceptions/sc68.md#跟进-ping-稿2026-12-18-起可发邮件发出满一周) |

三条稿子共同遵守：**一封就够**、**一句话决策**（明确写 no 也接受）、**不重复论证**。
发完只更新本表日期，不再追加第二封。

**2026-12-11 回信：LIC-04 获批。** Jürgen Wothke（同一天）回复 "Fine by me, however
Benjamin Gerard is the author of the original sc68 code and you'll have to make sure that he is fine
with it too." —— 他自己那一层（`#ifdef EMSCRIPTEN` 分支 + `file68/replay.c`）不要求改措辞，
直接按我们 proposed wording 算数。于是 sc68 进商店的**唯一剩余阻塞是 LIC-03**。
回信里他把 `benjihan@users.sourceforge.net` 抄送了，属已知情况，不影响两条线各自独立。

**2026-12-11 新发现：LIC-03 有邮件通道了。** Jürgen 回信的 `抄送` 字段给出
`benjihan@users.sourceforge.net` —— SourceForge 用户名别名（`benjihan` 即 Benjamin Gérard），
与 LIC-01 记录的 `drfiemost@users.sourceforge.net` 同一套规则，可信度高。
两个后果：① Benjamin **今天已经收到过**这封请求（Jürgen 把回信抄给了他），直接发邮件不再是冷启动；
② 不再依赖安静的 `zingzong#2` issue 当唯一入口，但 issue 仍留作书面凭证。
邮件稿见 [`license-exceptions/sc68.md`](license-exceptions/sc68.md) 的「邮件跟进稿」。
**2026-12-11 当天已发出**（收件人 `benjihan@users.sourceforge.net`，无抄送，署名 `wangzhizhou`）；
首封不附 tarball，只报了 sha256，他索要 diff 再给。

⚠️ SF 别名只在对方账号仍开着邮件转发时有效（老账号经常不看）。所以顺序是：先发邮件 →
一周无回再回 issue ping（issue 里写明"已于某日发过邮件"，给两边留痕）。
原文存 [`license-exceptions/approvals/webaudio68.md`](license-exceptions/approvals/webaudio68.md)。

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

### 2026-12-11 通道核查（`gh` 实测）

| ID | issue | 状态 | 评论 | 对方最近活动 | 结论 |
|---|---|---|---|---|---|
| LIC-01 | [libsidplayfp#289](https://github.com/libsidplayfp/libsidplayfp/issues/289) | OPEN | 0 | `pushed_at` 2026-12-09（“Bump version”），仓库活跃，20 个 open issue | 人在、只是没回。**12-16 起可以 ping**，最多催一次 |
| LIC-02 | [pfusik/asap#5](https://github.com/pfusik/asap/issues/5) | OPEN | 0 | `pushed_at` 2026-11-26，全仓只有 2 个 open issue | 小仓库、低噪声，9 天未回略反常但不算异常。**12-16 起 ping** |
| LIC-03 | [benjihan/zingzong#2](https://github.com/benjihan/zingzong/issues/2) | OPEN | 0 | `pushed_at` **2023-11-17**（仓库基本停更，1 个 open issue） | ⚠️ **issue 基本没人看**，别再等。邮件通道是主路 |

结论：LIC-03 必须走邮件（`benjihan@users.sourceforge.net`）；LIC-01/02 的 issue 渠道是健康的，
只需耐心等 + 一次礼貌 ping。

附注：zingzong 最近一次提交的 author 名是 **`Ben G. Han`** —— Benjamin Gérard 常用的合并笔名（BGH），
不是另一个人；写信称呼 `Benjamin` 即可。

### 2026-12-13 第二次核查：能不能靠 issue 解决

三条仍 **0 评论、0 label、`updatedAt` = 创建时间**。但查到了三个能决定策略的证据：

| 证据 | 内容 | 含义 |
|---|---|---|
| [libsidplayfp#59](https://github.com/libsidplayfp/libsidplayfp/issues/59)（2022-12-23，标题 `GPLv3`，已关） | 有人问“能不能 GPLv2/v3 双许可”，drfiemost 回：README 已写 "or later"，所以没问题——并补一句 **"Also please use the discussion section for questions."** | 他不排斥谈许可，但**讨厌在 issues 里展开讨论**。我们这条请求被归到了“该去 Discussions 的问题” |
| drfiemost 的技术 issue 响应 | #276 十月连续 5 天来回；12-09 还在合 PR | 人没跑，只是我们这条被跳过 |
| pfusik 的响应 + 代码来源 | 11-28 当天回设计讨论；asap 由他自己的 `fut` 生成，基本**单一作者**（GPL-2.0-or-later） | 一人点头就够，授权面最小，风险最低 |

策略修正：

1. **LIC-01** 仍有希望，但 ping 要改形式：3 行以内 + 一个现成的决策链接（请求正文 / proposed wording /
   sha256 都不再重复），并明确“一句话 yes/no 即可，no 我也接受”。若想更贴他的习惯，可以同时在
   Discussions 开一条同内容的帖，在 issue 里留链接（不要两边都说一遍全部内容）。
2. **LIC-02** 同理，但他没有“别在 issue 里提问”的偏好记录，先按 issue ping，不动渠道。
3. **LIC-03** issue 无望（仓库停更），只看邮件 `benjihan@users.sourceforge.net`。

待注意：libsidplayfp 内含多处第三方代码（reSIDfp 等），维护者点头
doesn't 自动等于所有贡献者同意 —— 业界惯例就是这么做的，风险低，但对外表述不要说成“全体版权人同意”。
asap / zingzong 都是单作者，无此问题。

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
LIC-04 已于 2026-12-11 ✅ 获批，所以 sc68 现在**只看 LIC-03**。

⚠️ **2026-12-27 决策（方案 B）**：iOS 不再等许可结果 —— 带 full profile（23 格式）上架，
**知情接受 GPL 风险**；若收到拒绝或投诉，回滚到「去掉三个 GPL 解码器 + 服务端转码」再提交。
记录见 [`apple.md`](apple.md) 的 APP-01。许可沟通继续按本台账推进（拿到书面许可即风险归零），
但不再阻塞 App Store 提审。Android 侧本来就不需要例外，照常推进。

| 结果 | 客户端原生 | 走服务端 |
|---|---|---|
| 3 个全批准（sid + sap + sc68 的两个作者） | 23 个格式 | 无 |
| 只批 sid | 23 − sap/sc68 | sap、sc68 |
| 批了 LIC-03 但 LIC-04 被拒 | 仍是 23 − sap/sc68 | sap、sc68 |
| 全拒绝 | 20 个格式 | sid、sap、sc68（或按 [替代库调研](../compliance/apple.md) 换 SAP） |

**在等回复期间不要动架构**：`store` profile 的方案已经写清楚，随时可以启动，不必提前付代价。
