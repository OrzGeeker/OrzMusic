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
