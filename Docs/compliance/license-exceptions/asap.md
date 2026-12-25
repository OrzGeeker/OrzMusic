# LIC-02 · asap 例外请求草稿

> ✅ 2026-12-02：已改用 GitHub issue 发出 —— https://github.com/pfusik/asap/issues/5
> 下面的邮件正文与 issue 内容一致，保留作为存档。

- **收件人**：Piotr Fusik（GitHub `pfusik/asap` 的 issue / Discussions；项目主页
  https://asap.sourceforge.net/ 上也有联系方式）
- **主题**：`Request: App Store distribution exception for ASAP 8.0.0 (GPL-2.0-or-later)`
- **随信附上**：本目录上一级的「建议的许可条款文本」

> `asap` 是 GPL-2.0-or-later，我们的客户端按 GPL-3.0-or-later 分发，所以按 v3 的 §7
> 机制申请（"or later" 允许我们选 v3）。信里已经写明这一点，避免对方疑惑 v2 没有 §7。

---

```
Hello Piotr,

I maintain OrzMusic (https://github.com/OrzGeeker/OrzMusic), an open-source
chip-tune player: a Vapor server plus Apple / Android / Web clients. The decode
engine lives in our own SDK, OrzAudioCore
(https://github.com/OrzGeeker/OrzAudioCore, tag v1.6.0), which statically links
ASAP 8.0.0 for the Atari 8-bit formats (SAP among them). The SDK is public, the
release tarball pins every third-party source by SHA-256, and the client is
distributed under GPL-3.0-or-later.

I would like to ship the client on the Apple App Store and Google Play, and
that is where I need your help.

Apple's distribution terms (code signing, DRM, device and usage limits) are
widely considered to be "additional restrictions" that the GPL does not allow,
and GPLv3 section 6 (Installation Information) cannot be satisfied on iOS at
all. So today the store build cannot include ASAP, and SAP files have to be
decoded on our server instead — which costs seek, first-frame latency and
offline playback.

I am asking for a narrow, written additional permission, not a change to your
license for anyone else. Since ASAP is GPL-2.0-or-later and our client is
GPLv3, the permission would be granted under GPLv3 section 7:

  - scope: conveying the *binary* of an application that links ASAP through the
    Apple App Store, Google Play or the Microsoft Store, notwithstanding GPLv3
    sections 6 and 11;
  - conditions: the complete corresponding source of ASAP (including any patch
    we apply) stays available under the GPL to every recipient; all copyright
    notices and license texts are preserved and shown in the app's
    "Licenses / 开源许可" screen; the permission does not allow relicensing
    ASAP, and grants nothing for binaries distributed outside those stores.

A ready-to-use text is at the bottom of this mail. Please reword it however you
like — a one-line confirmation in your reply is enough for us to record and
follow.

What you get from us: the unmodified 8.0.0 release is linked as-is (any patch
goes to you first and is published as a diff), ASAP is credited in the in-app
license screen and in our notices, and the pinned source tarballs stay public
at the exact version we ship.

If you would rather not grant this, that is completely fine — tell me and I
will keep SAP decoding server-side. Honestly, POKEY plus a 6502 core is the one
of our three GPL decoders I could actually re-implement from scratch; a "no"
would cost a few weeks and some accuracy, but it is survivable.

Thank you for ASAP — it is by far the most accurate SAP player I found, and the
reason we did not write our own POKEY core in the first place.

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
    modifications you made — is made available under the GPL to every recipient
    of that binary;
(b) all copyright notices, license texts and attribution are preserved in the
    application and shown in an in-app "Licenses / 开源许可" screen;
(c) this permission is limited to distribution through the stores listed
    above. It does not permit relicensing this Program under any other terms,
    and it grants nothing for binaries distributed outside those stores.
```

---

## 发送前自查

- [ ] 换真实署名
- [ ] 别提到"我们也在用 asap 的服务端版本"之外的商业信息
- [ ] 记住承诺：**补丁先发给他们**

---

## 跟进 ping 稿（✅ 2026-12-25 已发出）

> 已发：https://github.com/pfusik/asap/issues/5#issuecomment-8058845822

原请求 2026-12-02 发出，两周零回复。ping 的三条原则：

1. **一封就够**：只发一次，之后再无回复就按"无回复=拒绝"处理，不再追问。
2. **一句话决策**：明确写出「yes / no 一句话就够」和「no 我也接受」，把对方的
   决策成本压到最低——这类维护者通常不是不同意，而是"要写一段话解释"太贵。
3. **不重复论证**：不重新贴请求全文，也不加新理由。原 issue 里已经有全部内容，
   再贴一遍只会让回复变成"写一篇论文"。

### 草稿（贴在 [pfusik/asap#5](https://github.com/pfusik/asap/issues/5)）

```markdown
Ping, sorry to bump. Same narrow request as before: a GPLv3 §7 permission to
ship the ASAP binary through app stores, with source staying GPLv3 and public.
A one-line "yes" or "no" is enough — if it's no, just say so and I'll drop it.
```
