# 历史资料

这里保留当时的设计、实现依据和验收证据。文中“当前”“下一版”、分支选择与工具要求只适用于写作当时。安排开发请看[现行路线图](../ROADMAP.md)，核对版本和未验项目请看[项目状态](../STATUS.md)。

## 归档范围与验收

本次整理从探针到 v0.1.0 的历史资料、工具迁移记录和已完成的 01 计划。保留原始验收结果与尚未复测的事项，分开现行与历史入口。退役工具的本地残留按工作树校验后留档。应用代码、设备数据和仍引用旧工具的分支保持原样。

验收时核对仓库内链接、看板引用、根目录工具及归档文件的校验值，确认现行入口能说明开发次序及原因。

## 按问题查找

| 想查什么 | 历史材料 |
| --- | --- |
| 01 怎样归位，哪些文件有副本，旧累计如何处理 | [原计划](plans/01-baseline.md) · [工作树清单和隔离库验证](specs/baseline-history.md) |
| 已装包对应哪个提交，哪些项有真机证据 | [v0.1.0 及更早验收](STATUS.md) · [配套包审核](specs/phone-integration.md) |
| 手表录入与收尾当时如何约定 | [训练与收尾](specs/watch-training.md) · [稿2 交互](specs/phase1-slice3-ui.md) |
| 手机本机库、同步和 Windows 服务的演变 | [手机优先蓝图](specs/phase1-ios-phone-first.md) · [离线同步](specs/phase1-slice2-sync.md) · [服务端](specs/phase1-slice1-server.md) |
| 早期为什么选手表和侧载 | [环境探路](watch-app-findings.md) · [权限探针](specs/phase0-probe.md) |
| 哪些计划与工具已被替代 | [架构草案](architecture-skeleton.md) · [Phase 1 初版路线](specs/phase1-roadmap.md) · [旧看板](BACKLOG.md) · [地图迁移](specs/project-map.md) |
| 当时有哪些经验 | [Phase 0 复盘](retro/phase0.md) · [Slice 3 复盘](retro/phase1-slice3.md) |

## 本地工具退役记录

主线在 74f2c5a 改用 Groma 和 Backlog.md，旧版 AOCI 不再参与开发和 CI。Git 切换分支时保留了忽略的运行文件。2026-12-21 将两处旧目录及一份停用的配置备份移入本机 `build/baseline-01/`，未提交其内容。

| 原位置 | 本地备份名 |
| --- | --- |
| 根目录 `.aoci/` | `retired-index-root/`，127 个文件 |
| `build/worktrees/phone-integration/.aoci/` | `retired-index-integration/`，44 个文件 |
| `.codex/config.toml.backup.aoci-20261220` | `config.toml.backup.aoci-20261220` |

两个目录各有同名的 `.sha256` 清单。清理 build 前先移出需要保留的副本。其余七个旧工作树的相应文件仍受各自分支版本控制，保持原样。主线保留忽略规则，避免旧工具生成物被误提交。
