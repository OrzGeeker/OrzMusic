# LIC-02 · asap 例外 —— ✅ 获批

- **许可人**：Piotr Fusik（asap，GPL-2.0-or-later）
- **回复日期**：2026-12-28（issue 关闭时间 2026-12-28T20:32:16Z）
- **渠道**：GitHub issue [pfusik/asap#5](https://github.com/pfusik/asap/issues/5#issuecomment-…)
  （12-02 发出请求，12-25 ping，12-28 回复并关闭 issue）
- **覆盖范围**：asap 的二进制随应用进 Apple App Store / Google Play / Microsoft Store，
  源码维持 GPLv3 兼容且公开 —— 即我们原信里的 narrow GPLv3 §7 permission。
  他**没有要求任何改写措辞**，明确用了 "yes"。

## 回复原文（逐字）

```
I'm sorry for the delay. I recently switched the license my other project,
RECOIL (https://recoil.sourceforge.net), from GPL 2+ to MIT. I consider doing the
same for ASAP soon, but I couldn't find time for that this month.

Your request looks reasonable, so "yes".

BTW, please use ASAP 8.0.1.
```

## 解读与边界

- **"Your request looks reasonable, so 'yes'"** = 对我们原请求（窄范围、仅商店二进制、
  源码保持 GPLv3 公开、不 relicense）的明确同意，无需再补文本。
- **版本要求**：他明确说 `please use ASAP 8.0.1`。当时 vendored 的是 8.0.0，
  已于 2026-12-30 升到 8.0.1，随 OrzAudioCore 1.6.1 发布并由 OrzMusic 锁定消费
  （8.0.1 的 README/COPYING 仍是 GPL-2.0-or-later，许可结构没变）。
- **未来可能 MIT**：他考虑把 ASAP 也改成 MIT（像 RECOIL 那样）。若真发生，
  sap 的许可问题会自动消失，我们只需在升级时更新 THIRD_PARTY_NOTICES。
- 这条同意只覆盖 asap 本身；libsidplayfp（LIC-01）与 sc68（LIC-03/04）独立。

## 待办

- [x] 2026-12-30 已回谢（[评论](https://github.com/pfusik/asap/issues/5#issuecomment-8192998710)）：确认迁到 8.0.1；若日后改 MIT 我们照常更新 notices。
- [x] 把 vendored asap 从 8.0.0 升到 8.0.1（2026-12-30 完成，OrzAudioCore 1.6.1 / P2-7）
- [x] 台账 LIC-02 → ✅ 获批；`apple.md` APP-01 表同步
