# VLoad（攀岩负荷与伤病管理系统）

纯个人自用的抱石数据采集与负荷管理系统（远端仓库：`https://github.com/n0wtide/VLoad`，Phase 0 探针包暂用代号 `ClimbProbe`）：以 Apple Watch 极简盲操采集为基础，同步至 iPhone 宿主及 Windows 本机 TypeScript + SQLite 后端，逐步演进双轨负荷预警、跨馆硬度校准与伤病恢复追踪。

**当前阶段**　`Phase 1 Slice 1–2` 已完成真机与双端 CI 验收（本机 SQLite 后端 + 18 家门店自动认馆 + Watch → iPhone → Windows 全链路离线同步已打通），**Slice 3 正在开发**。Watch 四页录入和跨场续磕已接入，用户已实测 40 mm 精修版并反馈续磕短按问题。下轮训练控制和收尾功能已定范围，尚未实现。分支及验证状态见 [STATUS](docs/STATUS.md)。

## 文档导航

| 文档 | 用途 |
| --- | --- |
| [AGENTS.md](AGENTS.md) | 协作宪章、工具分工（GitHub CI + `/neat` + `AOCI`）与 4 条开发铁律 |
| [docs/STATUS.md](docs/STATUS.md) | 当前进度与下一步交接卡 |
| [docs/specs/phase1-roadmap.md](docs/specs/phase1-roadmap.md) | Phase 1 近期垂直切片执行路线图 |
| [docs/specs/phase1-slice1-server.md](docs/specs/phase1-slice1-server.md) | Slice 1 规格（本机后端、SQLite 4 表、幂等同步与 CI） |
| [docs/specs/phase1-slice2-sync.md](docs/specs/phase1-slice2-sync.md) | Slice 2 规格（18 门店自动认馆、离线队列同步与 HKWorkoutSession 加固） |
| [docs/specs/phase1-slice3-ui.md](docs/specs/phase1-slice3-ui.md) | Watch 操作、稿2 交互约定与真机验收项 |
| [docs/specs/watch-training.md](docs/specs/watch-training.md) | 下一版 Watch 交互、训练控制、收尾与录像验收依据 |
| [docs/specs/phase0-probe.md](docs/specs/phase0-probe.md) | Phase 0 探针规格书与验收标准 |
| [docs/retro/phase0.md](docs/retro/phase0.md) | Phase 0 三句复盘与 AC-4 到期备忘 |
| [docs/architecture-skeleton.md](docs/architecture-skeleton.md) | 整体产品与系统架构骨架（v0.4） |
| [docs/watch-app-findings.md](docs/watch-app-findings.md) | Windows 开发机 + Apple Watch 侧载探路记录 |
| [docs/BACKLOG.md](docs/BACKLOG.md) | 需求防火墙 / 后续阶段待办蓄水池 |

## 本地启动与构建验证

1. **启动 Windows 本机后端**：在 `d:\Pi\watch-app` 运行 `npm --prefix server start`，终端将打印 `http://0.0.0.0:8787` 与局域网 IPv4 地址；浏览器访问 `http://127.0.0.1:8787/` 查看门店色标与已同步场次明细（测试命令：`npm --prefix server run typecheck && npm --prefix server test`）。
2. **构建未签名 IPA（云端 CI）**　`main`、`feat/**`、`fix/**` 和 `ci/**` 上的 Watch 变更推送会触发 `.github/workflows/build-unsigned-ipa.yml`（`macos-15`）。其他分支可在 Actions 选择对应分支手动运行。流程先跑 Swift 测试与渲染，再编译打包。下载 `Watch-layout-preview` 和 `ClimbProbe-unsigned-ipa`。后端与索引检查由 `.github/workflows/server-ci.yml` 执行。
3. **签装到真机**：在 Windows 打开带 `HK421J6T7P` HealthKit 补丁的 `WatchBridge`（`n0wtide/WatchBridge@feat/healthkit-capability`，勿用未打补丁的 `v0.1.8`）将 IPA 签装到配对的 iPhone 与 Apple Watch SE。若在校园网/隔离 Wi-Fi 遇大包超时，用个人热点或常规路由器局域网直连同步。
