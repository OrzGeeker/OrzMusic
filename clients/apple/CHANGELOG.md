# 更新日志 · OrzMusic Apple 客户端

Apple 客户端版本独立于服务端和 Android。版本唯一来源是
[`version.properties`](version.properties)，发版入口是
`bash scripts/apple-release.sh`。

## [0.4.1] - 2026-11-30

- 从 [EasyApple](https://github.com/EasyIndie/EasyApple) `1189810` 的
  `apps/OrzMusic` 迁入 `clients/apple`；迁移提交是 refactor，不改变版本。
- SwiftUI iOS/macOS 客户端、OrzAudioCore v1.4.0 full 流式解码、
  Swift Testing / conformance / 真机冒烟链路随源码一起迁移。
- 构建、单测、打包脚本改为本目录自洽，不依赖 EasyApple 的 `tools/`。
