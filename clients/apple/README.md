# OrzMusic · Apple 客户端

[OrzGeeker/OrzMusic](https://github.com/OrzGeeker/OrzMusic) 的 iOS / macOS 客户端。
后端是 KeyGen Music / 芯片音乐 / 模块音乐曲库与播放服务（Swift Vapor）；本客户端只消费
其 HTTP API，并与 `clients/android/` 保持同一套播放语义。

| | |
|---|---|
| Bundle ID | `com.jokerhub.orzmusic.apple` |
| 最低系统 | iOS 26 / macOS 26 |
| 解码 SDK | OrzAudioCore v1.6.0 `apple-full`（ABI 1.1，23 格式） |
| 版本 | [`version.properties`](version.properties)（Apple 独立版本线） |
| 许可证 | **GPL-3.0-or-later**（见 [`LICENSE`](LICENSE) / [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)） |

## 功能

- SwiftUI + Liquid Glass：固定深色品牌外观，iOS/macOS 自适应；窄屏单栏，宽屏侧栏 + 六列表格 + 播放坞
- 曲库分页、分组/格式筛选、搜索防抖、播放队列、歌单保存/加载/删除
- `directFile` / `serverDecode` 走 AVPlayer；模块/芯片格式走 OrzAudioCore 原生流式 PCM
- `NativePCMPlayer`：后台解码 → ring buffer → `AVAudioEngine` / `AVAudioSourceNode`；不写整曲 WAV
- `MediaSessionController`：锁屏 / 控制中心 / 耳机线控（真机安装已验，锁屏/线控待人工点验）
- 跨端 conformance：和 upstream v1.6.0 macOS 报告比对 PCM / seek / lifecycle

## 构建 / 测试

```bash
# 宿主（Swift Testing）
./scripts/test.sh

# iOS 模拟器运行时单测（默认 iPhone 17）
./scripts/test-ios.sh
./scripts/test-ios.sh --device "iPhone 18 Pro"

# 打包 macOS / iOS 模拟器
./scripts/bundle.sh --platform macOS
./scripts/bundle.sh --platform iOSSimulator

# 模拟器安装/启动
./scripts/run-sim.sh --device "iPhone 18 Pro"

# 跨端 conformance（手动；fixture 不入库）
./scripts/conformance.sh
```

第一次构建会从 GitHub Release 下载 `OrzAudioCore-1.6.0-apple-full.xcframework.zip`
（约 12MB，checksum 固定在 [`Package.swift`](Package.swift)）；之后走 SwiftPM 缓存。

## 真机

真机使用 Xcode Automatic Signing 生成的 development/wildcard profile。profile 只放在
本机 `~/Library/MobileDevice/Provisioning Profiles/`，**不提交仓库**。

```bash
./scripts/run-device.sh --udid <iPhone-SE-UDID> \
  --launch-arg -OrzAutoPlayFormat --launch-arg mod \
  --screenshot /tmp/orz-se.png

./scripts/run-device.sh --udid <iPad-UDID> \
  --launch-arg -OrzAutoPlayFormat --launch-arg mod \
  --screenshot /tmp/orz-ipad.png
```

`run-device.sh` 会按 UDID + Bundle ID 自动挑 profile，调用 `bundle.sh --platform iOSDevice`
签名，再通过 `devicectl` 安装/启动。正式分发/App Store 仍受 GPLv3 约束，暂不进入发布流程。

## 文档

- [架构与跨端对齐](docs/architecture.md)
- API / 格式 / 品牌以仓库根为唯一来源：
  - [`Docs/api.md`](../../Docs/api.md)
  - [`Docs/format-support.md`](../../Docs/format-support.md)
  - [`Resources/Public/brand/orz-logo.svg`](../../Resources/Public/brand/orz-logo.svg)
- 通用设备/OCR 工具仍在 [EasyApple](https://github.com/EasyIndie/EasyApple)；
  本目录的构建/测试/发版脚本不依赖它。

## 已知限制

- 艺术家页 / 专辑页未做；歌单没有改名和逐首排序。
- 定位当前曲目、键盘快捷键、App 图标与商店物料未做。
- 锁屏 / 控制中心 / 耳机线控 / CarPlay 需要人工真机点验。
- `serverDecode` 的原生失败会回落到 `/stream`；`wasmDecode` 没有服务端兜底。
- 真实设备 / 长曲目 underrun 仍需压测。
