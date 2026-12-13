# LIC-04 · webAudio68 例外 —— ✅ 获批（附条件）

- **许可人**：Jürgen Wothke（webAudio68，© 2014）
- **回复日期**：2026-12-11（对方回信时间；我们发出时间为 2026-12-11 07:12，原信见
  [`../webaudio68.md`](../webaudio68.md)）
- **渠道**：邮件，主题沿用 `Request: App Store distribution exception for webAudio68 / sc68 2.2.1 (GPLv3 §7)`
- **覆盖范围**：`sc68-webaudio68-2.2.1-orz` 源码树里属于他的那一层
  （`#ifdef EMSCRIPTEN` 适配分支 + `file68/replay.c`），仅限 Apple App Store / Google Play /
  Microsoft Store 的二进制分发，措辞即我们原信的 proposed wording（他自己不要求改写）。

## 回信原文（逐字转录）

```
Hi wangzhizhou

Fine by me, however Benjamin Gerard is the author of the original sc68 code and you'll have to make sure
that he is fine with it too.

Cheers,

Jürgen
```

## 解读与边界

- „Fine by me" = 对他自己那一层的书面同意，**不需要再补措辞**；他的条件是
  Benjamin Gerard 也要同意 —— 那正是 LIC-03（[`../sc68.md`](../sc68.md)，
  issue <https://github.com/benjihan/zingzong/issues/2>），仍在等回复。
- 所以 LIC-04 记为 ✅，但 **sc68 进商店仍被 LIC-03 卡住**；两者必须同时获批。
- 注意他回信时把 `benjihan@users.sourceforge.net` 抄送了（回信头 `抄送` 字段）。
  这不是问题（我们的口径本来就是"两封信各自独立、内容一致"），但记录在案：
  Benjamin 已经看到过 webAudio68 这份请求。
- 顺带确认：他的同意不覆盖 pristine sc68 核心，也不覆盖未来版本（例如他 3.x SNDH 分支）；
  如果以后升级 vendored 版本，需要重新确认或沿用同一封回复的适用范围（同一层 code，风险低，
  但升级时在台账里注明）。

## 待办

- [x] 台账 LIC-04 → ✅ 获批
- [x] 2026-12-11 已回信答谢（确认按他原话记录、告知已单独联系 Benjamin 并给出 issue 链接、
      声明源码/diff 公开；未再索取额外东西）—— 回信原文待补到本节
- [ ] LIC-03 有结果后一起落到 `Docs/compliance/`、两端 `THIRD_PARTY_NOTICES.md` 的 GPL 小节
- [ ] 开始 2 周跟进窗口：LIC-03（2026-12-03 发出）→ 2026-12-17 起可在 issue 里礼貌 ping
