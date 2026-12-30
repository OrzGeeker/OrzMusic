# CI：macOS runner 选择策略（2026-12-30）

## 结论

| 工作流 / job | 日常 PR & main push | 每日定时 / workflow_dispatch 默认 | 发布（tag） |
|:--|:--|:--|:--|
| `orzmusic.yml` → `macos-audio-core-smoke` | **`macos-26-intel`** | **`macos-26`**（arm64，主架构原生） | — |
| `apple.yml` → `apple-client` | **`macos-26-intel`** | **`xcode-27`**（arm64 + Xcode 27，完整回归） | — |
| `apple-release.yml` → `macos` / `ios` | — | — | **`xcode-27`**（可用仓库 variable `APPLE_RELEASE_RUNNER` 覆盖） |

- 全部是公共仓库**免费的标准 GitHub-hosted runner**（没有引入 larger runner 或 self-hosted）。
- 标签显式写版本，不用 `macos-latest`。
- **required check 名称不变**：`application-tests`、`macos-audio-core-smoke`。
- 任一 workflow 都可通过 `workflow_dispatch` 的 **`runner` 输入**手动换标签；发布工作流用
  repository variable `APPLE_RELEASE_RUNNER` 覆盖（不用改 workflow）。

## 证据（2026-12-30 调查）

### 1. 排队取消是容量问题，不是代码失败

`actions/jobs/{id}` 注解（2026-12-29 ~ 12-30 多次）：

```
The job was not acquired by Runner of type hosted even after multiple attempts
Due to capacity constraints, jobs targeted ...
```

伴随特征：`runner_name` 为空、`steps` 为空、排 901s 后被取消；**`macos-15`、`macos-26`、`xcode-27`
三个 arm64 标签都中过**（说明是共享的 arm64 容量池，不是某一个标签过时）。同一时期的成功 run
等待 300~6955s 不等，而拿到机器后 job 本身只跑 13~16s（smoke）或 ~17min（apple-client 全量）。

另有两条独立证据：
- `apple-client` 在 arm64 上实测 ~17min，曾两次撞 35min `timeout-minutes` 超时 → 本次把超时放宽到 50min。
- `Canceling since a higher priority waiting request for <group> exists`：这是 `concurrency:
  cancel-in-progress` 对同 ref 新 run 的正常取消（连推两次时触发）。

### 2. 官方 runner 规格（docs.github.com/actions/reference/runners/github-hosted-runners）

公共仓库的标准 GitHub-hosted runner **免费且不限量**：

| 架构 | 规格 | 标签 |
|:--|:--|:--|
| macOS **arm64** | 3 vCPU (M1) / 7 GB | `macos-latest`、`macos-15`、`macos-26`、`xcode-27` |
| macOS **Intel x64** | **4 vCPU / 14 GB** | `macos-26-intel`、`macos-15-intel` |

`actions/runner-images` 现状：
- `macos-26` / `macos-26-intel`：当前 GA（默认 Xcode 26.6；`macos-latest` 指向 `macos-26`）。
- `xcode-27`：macOS 26 arm64 + Xcode 27。
- `macos-15`：仍 GA，但**弃用从 2027-08-02 开始、2027-11-29 完全下线**（announcement #15456），
  且停在 Xcode 26.0~26.3 —— 不再作为主力。
- `macos-14` 已退休（2026-11-02 arm64）。

### 3. 项目最低要求与 Intel 兼容性

| 项 | 要求 | Intel `macos-26-intel` 能否满足 |
|:--|:--|:--|
| Swift tools | 根包 6.0；`clients/apple` **6.2**（`defaultIsolation(MainActor)`） | ✅ 默认 Xcode 26.6（Swift ≥6.2） |
| 部署目标 | iOS / macOS **26.0** | ✅ Xcode 26.x 带 iOS 26 / macOS 26 SDK |
| OrzAudioCore XCFramework 切片 | `ios-arm64`、`ios-arm64_x86_64-simulator`、`macos-arm64_x86_64` | ✅ 有 x86_64 模拟器 + macOS 通用切片 |
| 服务端原生 SDK 资产 | lock 里已有 `macos-x86_64` full | ✅（本次在 `script/update-audio-core-server.sh` 补 `Darwin:x86_64` 分支） |
| 模拟器压测二进制 | 必须宿主同架构 | ✅（本次在 `clients/apple/scripts/bundle.sh` 让 iOSSimulator triple 按 `uname -m` 选） |
| bash 3.2 脚本语义 | `make script-test` | ✅ Intel 镜像仍是 Bash 3.2.57 |
| Node / Python | 浏览器测试用 Node 22（跑在 ubuntu job）；脚本用 python3 | ✅（mac 镜像 Python3 3.14） |
| 是否依赖 arm64-only 原生测试 | 无；项目主架构是 Apple Silicon，但没有只能在 arm64 执行的断言 | ✅ 可迁移 |

## 设计

1. **日常 PR / main push 走 Intel 池**（`macos-26-intel`）：4C/14GB，与紧张的 arm64 池独立；
   smoke job 只跑 bash 脚本测试 + 原生 SDK 冒烟，apple-client 全量在 x86_64 模拟器上跑
   host tests / iOS 模拟器单测 / 快速切歌压测 / 模拟器与 macOS 构建。
2. **主架构原生验证保留在每日定时（+ 手动 dispatch）**：
   - `apple.yml` 每天 03:17 UTC（schedule 触发即 `FORCE_FULL=true`）在 **`xcode-27`**（arm64 + Xcode 27）
     上跑完整 13 步回归；
   - `orzmusic.yml` 每天 03:07 UTC 在 **`macos-26`**（arm64）上跑完整全量兜底。
   - 这两条不阻断 PR，但每天都会在 GitHub 上留下 arm64 成功记录。
3. **发布工作流保持 arm64 + Xcode 27**（产物架构与签名来源一致）；容量紧张时用
   `APPLE_RELEASE_RUNNER=macos-26` 这样的 repository variable 切换（切换要记录在发布 note 里）。
4. **`workflow_dispatch.inputs.runner`**：两个日常 workflow 都能手动指定
   `macos-26` / `macos-26-intel` / `xcode-27`，方便容量变化时快速验证。

## 回退

- 最快：对某个 PR/手动 run 用 `workflow_dispatch` 的 `runner` 输入切回 `xcode-27` / `macos-26`。
- 发布：设 repository variable `APPLE_RELEASE_RUNNER`（默认 `xcode-27`）。
- 代码回退：revert 本策略的 commit（workflow 里的 `runs-on` 表达式、`script/update-audio-core-server.sh`
  的 `Darwin:x86_64` 分支、`clients/apple/scripts/bundle.sh` 的模拟器 triple 选择、本文件）。
- 若 Intel 镜像出现不兼容/超时：把 `apple.yml` / `orzmusic.yml` 的日常分支改回 arm64 标签即可，
  不需要改测试内容。

## 风险与再评估触发条件

- **Intel 平台未来退役**：GitHub 目前把 `macos-26-intel` 列为公共仓库标准免费 runner；若官方发布
  Intel 弃用公告，需要把日常路径迁回 arm64 并重新评估（届时可考虑 larger runner 或自托管）。
- **日常 Xcode 版本 26.6 vs 定时/发布 Xcode 27**：日常在 Xcode 26.6 上验证，release/nightly 在 Xcode 27；
  两套都必须保持绿。
- **arm64 夜间路径仍可能排队**：schedule 不阻断合并，但若连续多日被容量取消，需要留意
  `xcode-27`/`macos-26` 的等待时间并在 `Docs/ci-runners.md` 更新证据。
- **容量会变化**：本策略基于 2026-12-30 的观测；若再次出现大量 `not acquired by Runner`，
  先看注解里的 "capacity constraints"，不要当作代码失败。

## 验证结果（2026-12-30，PR #148 / #149 / #150）

| run | job | runner | 等待 | 耗时 | 结果 |
|:--|:--|:--|--:|--:|:--|
| 52680152771 (#148) | `macos-audio-core-smoke` | `macos-26-intel` | 6s | 506s（含 SDK 下载 + 原生冒烟构建） | ✅ |
| 52680152775 (#148) | `apple-client`（全量 13 步，含模拟器单测 + 3 轮快速切歌压测） | `macos-26-intel` | 4s | 1434s（23m54s） | ✅ |
| 52683445233 (#149) | `apple-client`（全量） | `macos-26-intel` | 6s | 1564s（26m04s） | ✅ |
| 52683488749 (#150) | `macos-audio-core-smoke` | `macos-26-intel` | 4s | 481s | ✅ |
| 对照 52674237832 | `apple-client` | `xcode-27`（arm64） | 605s | 1036s（17m16s） | ✅ |
| 对照 52674237804 / 52673075271 / 52671272878 | `macos-audio-core-smoke` | `macos-26` / `macos-15`（arm64） | — | 901s 后取消 | ❌ 注解：`capacity constraints`，`runner_name` 为空、`steps=[]` |

结论：日常改走 `macos-26-intel` 后拿机等待从 300~22533s（或 15min 取消）降到 4~8s，
完整回归在 Intel 上耗时 ~24–26min（arm64 ~17min，50min 超时余量足够），所有测试（host tests、
iOS 模拟器单测、3 轮快速切歌压测、模拟器/macOS 构建、原生 SDK 冒烟）全部通过。
并发突增时 Intel 池也会出现几分钟等待（已观测到 235s / 683s），但没有再出现 15min 未分配取消。
