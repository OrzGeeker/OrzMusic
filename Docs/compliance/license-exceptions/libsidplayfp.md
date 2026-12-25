# LIC-01 · libsidplayfp 例外请求草稿

> ✅ 2026-12-02：已改用 GitHub issue 发出 —— https://github.com/libsidplayfp/libsidplayfp/issues/289
> 下面的邮件正文与 issue 内容一致，保留作为存档。

- **收件人**：Leandro Nini（`drfiemost@users.sourceforge.net`，源码头注释里的地址）；也可同步在
  GitHub issue（`libsidplayfp/libsidplayfp`）里公开提问
- **主题**：`Request: App Store distribution exception for libsidplayfp 3.0.2 (GPLv3 §7)`
- **随信附上**：本目录上一级的「建议的许可条款文本」

---

```
Hello Leandro,

I maintain OrzMusic (https://github.com/OrzGeeker/OrzMusic), an open-source
chip-tune player: a Vapor server plus Apple / Android / Web clients. The decode
engine lives in our own SDK, OrzAudioCore
(https://github.com/OrzGeeker/OrzAudioCore, tag v1.6.0), which statically links
libsidplayfp 3.0.2 for SID playback. The SDK is public, the release tarball
pins every third-party source by SHA-256, and the whole client is distributed
under GPL-3.0-or-later.

I would like to ship the client on the Apple App Store and Google Play. That is
where I need your help.

Apple's distribution terms (code signing, DRM, device and usage limits) are
widely considered to be "additional restrictions" that GPLv3 does not allow,
and GPLv3 section 6 (Installation Information) cannot be satisfied on iOS at
all. So today the App Store build cannot include libsidplayfp, and we have to
decode SID files on the server instead — which loses seek, makes the first
frame slower, and stops working offline.

I am therefore asking for a narrow, written additional permission — not a
change to your license for anyone else:

  - scope: distribution of the *binary* of an application that links
    libsidplayfp, through the Apple App Store, Google Play or the Microsoft
    Store, notwithstanding GPLv3 sections 6 and 11;
  - conditions: the complete corresponding source of libsidplayfp (including
    any patch we apply) stays available under GPLv3 to every recipient; all
    copyright notices and license texts are preserved and shown in the app's
    "Licenses / 开源许可" screen; the permission does not allow relicensing
    libsidplayfp under any other terms, and grants nothing outside those
    stores.

A ready-to-use text is at the bottom of this mail — feel free to reword it
entirely; a one-line confirmation in your reply is enough for us to record and
follow.

What you get from us: we link the unmodified 3.0.2 release (any patch is sent
to you first and published as a diff), we credit libsidplayfp and reSID in the
in-app license screen and in our notices, and we keep the pinned source
tarballs public at the exact version we ship.

If an exception is not something you want to grant, that is completely fine —
please just tell me, and I will keep SID decoding server-side and drop the
client-side decoder. If you would rather discuss a commercial or dual license
for store distribution, I am happy to hear the terms.

Thank you for libsidplayfp — the SID emulation quality is why we built the
player around it in the first place.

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

- [ ] 把 `<你的名字>` 换成真实署名（匿名请求基本不会被认真处理）
- [ ] 确认没有把**未公开**的服务器地址、密钥写进邮件
- [ ] 附上 `Docs/licensing.md` 的链接，让对方看到我们自己的许可说明
- [ ] 记住承诺：**补丁先发给他们**，否则条件 (a) 的"including any patch"会打脸

---

## 跟进 ping 稿（✅ 2026-12-25 已发出）

> 已发：https://github.com/libsidplayfp/libsidplayfp/issues/289#issuecomment-8058844684

原请求 2026-12-02 发出，两周零回复。ping 的三条原则：

1. **一封就够**：只发一次，之后再无回复就按"无回复=拒绝"处理，不再追问。
2. **一句话决策**：明确写出「yes / no 一句话就够」和「no 我也接受」，把对方的
   决策成本压到最低——这类维护者通常不是不同意，而是"要写一段话解释"太贵。
3. **不重复论证**：不重新贴请求全文，也不加新理由。原 issue 里已经有全部内容，
   再贴一遍只会让回复变成"写一篇论文"。

### 草稿（贴在 [libsidplayfp#289](https://github.com/libsidplayfp/libsidplayfp/issues/289)）

```markdown
Ping, sorry to bump. The ask is unchanged: a narrow GPLv3 §7 permission to ship
this library's binary through app stores, source staying GPLv3 and public.
A one-line "yes" or "no" is enough — if it's no, just say so and I'll drop it.

One thing I remembered later: back in #59 you asked for questions to go to
Discussions instead. If you'd rather answer there, say the word and I'll repost
it there and close this.
```

> 为什么提 #59：他 2022 年明确说过「问题请用 Discussions 区」。提一句等于告诉他
> "我读过你的规矩"，比再解释一遍许可条款有用；同时给他一条"换个地方回答"的下坡路。
