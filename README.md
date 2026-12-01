# VLoad（攀岩负荷与伤病管理系统）

纯个人自用的抱石数据采集与负荷管理系统（远端仓库：`https://github.com/n0wtide/VLoad`，Phase 0 探针包暂用代号 `ClimbProbe`）：以 Apple Watch 极简盲操采集为基础，同步至 iPhone 宿主及 Windows 本机 TypeScript + SQLite 后端，逐步演进双轨负荷预警、跨馆硬度校准与伤病恢复追踪。

**当前阶段**：`Phase 0` — Apple Watch 真机权限探针（验证免费 Apple ID + `WatchBridge` 下的 HealthKit 读写、`HKWorkoutSession` 霸屏及 7 天覆盖重签）。

## 文档导航

| 文档 | 用途 |
| --- | --- |
| [AGENTS.md](AGENTS.md) | 协作宪章、工具分工（GitHub CI + `/neat` + `AOCI`）与 4 条开发铁律 |
| [docs/STATUS.md](docs/STATUS.md) | 当前进度与下一步交接卡 |
| [docs/specs/phase0-probe.md](docs/specs/phase0-probe.md) | Phase 0 探针规格书与验收标准 |
| [docs/specs/phase1-roadmap.md](docs/specs/phase1-roadmap.md) | Phase 1 近期垂直切片执行路线图 |
| [docs/architecture-skeleton.md](docs/architecture-skeleton.md) | 整体产品与系统架构骨架（v0.4） |
| [docs/watch-app-findings.md](docs/watch-app-findings.md) | Windows 开发机 + Apple Watch 侧载探路记录 |
| [docs/BACKLOG.md](docs/BACKLOG.md) | 需求防火墙 / 后续阶段待办蓄水池 |

## Phase 0 快速验证（构建未签名 IPA → WatchBridge 装表）

1. 将本仓库推送到 GitHub，触发 `.github/workflows/build-unsigned-ipa.yml`（`macos-15` 云端编译并验证目录结构与 entitlements）。
2. 在 GitHub Actions 运行页下载产物 `ClimbProbe-unsigned-ipa`（内含 `ClimbProbe-unsigned.ipa`）。
3. 在 Windows 打开 `WatchBridge`，用免费 Apple ID 签名并安装到配对的 iPhone 与 Apple Watch SE，按 [docs/specs/phase0-probe.md](docs/specs/phase0-probe.md) 逐项验收。
