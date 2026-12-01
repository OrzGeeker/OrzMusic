# OrzAudioCore SDK 升级 runbook

升级步骤按顺序执行，任何一步失败都可以直接回滚（SDK 版本由
`audio-core-sdk.lock.json` 单点固定，回滚 = 改回旧版本 + 重装制品）。

升级前先读上游 release notes，确认：

- **ABI major** 是否变化（变化意味着需要改消费端代码，不只是换制品）；
- **ABI minor** 新增了哪些能力位/结构字段（消费端可以暂不使用，但要在文档登记）；
- 格式清单（manifest）是否有增删、`profile` 是否有调整；
- 是否有 decoder 行为修复 → `fingerprint`/`cacheNamespace` 会变，缓存自动失效。

## 1. 更新锁定版本

```bash
# 1) 改版本（唯一来源）
$EDITOR audio-core-sdk.lock.json     # version / tag / commit / assets.sha256

# 2) 安装三端制品（脚本会校验 checksum）
./script/update-audio-core-server.sh
./script/update-audio-core-web.sh
./script/update-audio-core-android.sh
```

Apple 客户端单独固定 xcframework：更新 `clients/apple/Package.swift` 的
`binaryTarget` URL（含版本号）与 `checksum`。

## 2. 同步文档与断言

```bash
make check-sdk-docs      # 缺一处就报文件名
```

需要人工确认的文件（脚本只查“是否提到当前版本”，语义仍需人看）：

| 文件 | 需要改什么 |
|---|---|
| `AGENTS.md` / `README.md` | SDK 版本与能力口径 |
| `Docs/orz-audio-core.md` | ABI 版本、新增接口、缓存口径 |
| `Docs/format-support.md` | 定位能力、格式清单变化 |
| `clients/apple/README.md`、`THIRD_PARTY_NOTICES.md`、`docs/architecture.md` | 制品版本、slice、许可 |
| `clients/apple/Tests/OrzMusicNativeTests/NativeDecoderTests.swift` | `buildInfo.version` / `cacheNamespace` 断言 |
| `clients/android/app/build.gradle.kts` | `orzAudioCoreVersion` |
| `clients/android/core/.../DecoderManifest.kt` | `SDK_VERSION` / `CACHE_NAMESPACE`（`gen-core-manifest.py` 生成） |

## 3. 验证

```bash
# 服务端 + 前端
swift build && make test

# Apple 客户端（含 conformance：与上游同版本 macOS 报告比对 PCM/seek/lifecycle）
cd clients/apple && ./scripts/test.sh && ./scripts/conformance.sh

# Android 客户端
cd clients/android && ./gradlew :core:test :app:testDebugUnitTest
```

跨端一致性（同一个 SDK 版本才能比）：

```bash
./script/update-audio-core-server.sh && swift run OrzAudioCoreSmoke
```

## 4. 观察缓存

- 服务端 PCM WAV 缓存键包含 `fingerprint`，升级后自动 miss 并重建；旧文件可留待
  `make maintain-decode-cache` 清理。
- 客户端 raw 缓存键是 `raw/<sha256>/<fingerprint>.<format>`，升级后同样自动
  miss；旧的 `<id>.<format>` 目录可以手动删除。
- `make decode-hits` 观察命中率是否在重建后恢复。

## 5. 回滚

```bash
git revert <upgrade-commit>            # 或手工改回 audio-core-sdk.lock.json
./script/update-audio-core-server.sh
./script/update-audio-core-web.sh
./script/update-audio-core-android.sh
swift build && make test
```

回滚不需要清缓存：旧 `fingerprint` 的缓存文件仍在磁盘上，回滚后直接命中。

## 检查清单

```text
[ ] release notes 看过（ABI / manifest / decoder 修复）
[ ] lock 文件已更新且三端制品校验通过
[ ] make check-sdk-docs 通过
[ ] swift build && make test 通过
[ ] Apple host tests + iOS 模拟器测试通过
[ ] Android core/unit 测试通过
[ ] 缓存命中率恢复正常
[ ] 记录升级原因与日期（CHANGELOG / 提交信息）
```
