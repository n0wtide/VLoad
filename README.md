# VLoad（攀岩负荷与伤病管理系统）

个人自用的抱石训练记录与复盘工具。Apple Watch 负责快速记录，iPhone 本机 SQLite 保存训练历史，Windows 可选备份。后续重点是看清选线、同档表现、训练量和身体感受如何一起变化。[远端仓库](https://github.com/n0wtide/VLoad)沿用 Phase 0 的探针包名 `ClimbProbe`。

**当前阶段**　Phase 1 Slice 3 已实测通过，现役包为 v0.1.0，已有训练记录均为测试样本。在手表训练版上接入 iPhone 训练库、单场复盘、逐条纠错和待续归档。Windows 副本备份默认关闭。见[集成规格](docs/specs/phone-integration.md)与[验证状态](docs/STATUS.md)。

**从这里开工**　[开发路线图](docs/ROADMAP.md)说明要做的六项工作和它们之间的关系。[01 项目整理与历史记录](docs/plans/01-baseline.md)已完成，接下来是 [02 语音复盘](docs/plans/02-recap.md)和 [03 同馆成长与训练投入](docs/plans/03-trends.md)。

## 本地导航

日常开发打开 `D:\Pi\watch-app`（main），从这里开短分支。[旧工作树与现役包对应关系](docs/specs/baseline-history.md)

在根目录运行 `node tools/project.mjs map` 打开架构图，`node tools/project.mjs board` 打开任务看板。[首次使用与刷新规则](docs/BACKLOG.md)

## 文档导航

| 文档 | 用途 |
| --- | --- |
| [AGENTS.md](AGENTS.md) | 协作宪章、工具分工（GitHub CI + `/neat` + 本地地图）与 4 条开发铁律 |
| [docs/STATUS.md](docs/STATUS.md) | 当前进度与下一步交接卡 |
| [docs/ROADMAP.md](docs/ROADMAP.md) | 开发目标、工作范围、依赖关系与专项计划书 |
| [docs/specs/phase1-slice1-server.md](docs/specs/phase1-slice1-server.md) | Slice 1 规格（本机后端、SQLite 4 表、幂等同步与 CI） |
| [docs/specs/phase1-slice2-sync.md](docs/specs/phase1-slice2-sync.md) | Slice 2 规格（18 门店自动认馆、离线队列同步与 HKWorkoutSession 加固） |
| [docs/specs/phase1-slice3-ui.md](docs/specs/phase1-slice3-ui.md) | Watch 操作、稿2 交互约定与真机验收项 |
| [docs/specs/watch-training.md](docs/specs/watch-training.md) | Watch 交互、训练控制、收尾与录像验收依据 |
| [docs/specs/phase0-probe.md](docs/specs/phase0-probe.md) | Phase 0 探针规格书与验收标准 |
| [docs/retro/phase0.md](docs/retro/phase0.md) | Phase 0 三句复盘与 AC-4 到期备忘 |
| [docs/architecture-skeleton.md](docs/architecture-skeleton.md) | 当前数据流与早期设计记录 |
| [docs/watch-app-findings.md](docs/watch-app-findings.md) | Windows 开发机 + Apple Watch 侧载探路记录 |
| [docs/BACKLOG.md](docs/BACKLOG.md) | 需求防火墙 / 后续阶段待办蓄水池 |

## 本地启动与构建验证

1. **启动可选的 Windows 本机后端**：在 main 工作树根目录运行 `npm --prefix server start`，终端将打印 `http://0.0.0.0:8787` 与局域网 IPv4 地址；浏览器访问 `http://127.0.0.1:8787/` 查看门店色标与已同步场次明细（测试命令：`npm --prefix server run typecheck && npm --prefix server test`）。
2. **构建未签名 IPA（云端 CI）**　`main`、`feat/**`、`fix/**` 和 `ci/**` 上的 Watch 变更推送会触发 `.github/workflows/build-unsigned-ipa.yml`（`macos-15`）。其他分支可在 Actions 选择对应分支手动运行。流程先跑 Swift 测试与渲染，再编译打包。下载 `Phone-layout-preview`、`Watch-layout-preview` 和 `ClimbProbe-unsigned-ipa`。后端类型检查和测试由 `.github/workflows/server-ci.yml` 执行。
3. **签装到真机**：在 Windows 打开带 `HK421J6T7P` HealthKit 补丁的 `WatchBridge`（`n0wtide/WatchBridge@feat/healthkit-capability`，勿用未打补丁的 `v0.1.8`）将 IPA 签装到配对的 iPhone 与 Apple Watch SE。若在校园网/隔离 Wi-Fi 遇大包超时，用个人热点或常规路由器局域网直连同步。
