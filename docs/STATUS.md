# STATUS — 现役状态与交接卡

- **更新日期**：2026-12-12
- **当前阶段**：Phase 1 Slice 3。Phone-First Step 2 位于 `feat/ios-phone-first-backend`，等待 macOS CI 与双端真机验收。

## Phone-First Step 2

- iPhone 将训练、历史岩馆色标、尝试纠错与归档写入本机 SQLite。训练可靠入库后向 Watch 发回执，接力条由本机历史计算。
- 首次打开时迁移原 JSON 队列，旧文件保留在 `VLoadiOS`。迁移报告位于 `VLoadiOS/MigrationReports`，导入异常可在训练列表查看。
- 整库 JSON 可从文件 App 导出和恢复。Windows 副本备份默认关闭，原服务地址保留。旧版 Windows 有并发版本覆盖窗口，支持范围以服务端能力为准。
- Xcode CI 增加纯 Swift 手机后端测试，包含 SQLite 事务、旧数据迁移、迟到回执、整库替换恢复和大快照乱序到达。macOS 测试、IPA 构建及配对真机结果待记录。验收依据见 [Phone-First 蓝图](specs/phase1-ios-phone-first.md)。

## Watch 稿2 实现进度
- 准备页、训练控制、实时指标、接力条、双页录入和嗑线计数已接入本地草稿与跨场同步。操作见 [Slice 3 规格](specs/phase1-slice3-ui.md)。手机整理本地岩馆与待续线路后推送完整目录。
- 自动检查覆盖 TypeScript 和 Vitest，以及 macOS 构建中的 Swift 草稿、标签、暂停、续磕、撤销、压缩传输和旧草稿兼容测试。真机触控、表冠、垂腕、HealthKit 霸屏及双端接力仍待验收。
- iPhone 已有基本补录、纠错与归档入口。手机及网页视觉改版在后续切片。热身和 ASCII 背景独立迭代。

## Slice 2 历史验收
- 按 [Slice 2 规格](specs/phase1-slice2-sync.md) 打通「自动认馆 + Watch → iPhone 持久化队列 → Windows SQLite」全链路：共享深圳 15 + 珠海 3 共 18 家 WGS-84 门店种子（普岚永新汇与方程式珠海暂用通用 8 色占位，待拍照校准），含 60 秒过期刷新 / `>150m` 精度过滤 / 404 自愈补建。
- 加固 Watch 端 `HKWorkoutSession` 生命周期（`stopActivity` → `.stopped` → `endCollection` → `finishWorkout` → `end` + 闪退恢复），消除 `transaction block failed without an error` 报错；Watch SE + iPhone 实测通过 47s 训练、`74.7/81 BPM`、`0.512 kcal`、`5 active / 7 total` 明细及离线新建岩馆（`宿 舍`）先建后同步（手机热点绕过 `SYSU-SECURE-2.4G` >1400B MTU 黑洞）。
- 门禁与 CI 全绿：`tsc --noEmit` 0 错误、`vitest run` **9/9** 通过、`aoci check --quiet` 退出码 `0`；GitHub Actions `Server & AOCI CI`（`46899504630`）与 `Build Unsigned Watch Companion IPA`（`46899504315`）均全绿。

## 遗留与顺手优化项
- **Phase 0 AC-4（7 天覆盖重签，非阻塞）**：首次带 HealthKit 签名时间 `2026-12-02 ~14:15`；原 Phase 0 本地 IPA 已被同 Bundle ID（`com.ming9od.climbprobe`）的 Slice 2 包覆盖（原始归档仍在 GitHub Actions 保留 30 天），原计划 `2026-12-09` 到期，结果待核实。可用同包名 IPA + 补丁版 `WatchBridge.exe` 覆盖重签核验 7 天续签。
- **小优化待办**：`server/src/index.ts` 启动打印 LAN IPv4 时过滤 `FlClash` / `Radmin VPN` 等虚拟网卡（已登记至 [BACKLOG.md](BACKLOG.md)）。

## 下一步
1. 签装功能分支 IPA，确认 40 mm 真机上系统时间与标签不重叠，短按 4 不误触扩展列，双选只写入一条。验证暂停时长、结束确认和镁粉误触。
2. 关闭 Windows 测试两场离线续磕、重传回执、归档及误撤回恢复。另测超容量目录在两种到达顺序下的保留与替换。
3. 验证旧数据迁移、文件 App 导出与恢复，以及重启后的修订。记录 macOS CI 和真机证据后再安排合并与打标签。

## 既往验收
- [Slice 1](specs/phase1-slice1-server.md)（AC-1 ~ AC-5）与 Phase 0（AC-1 ~ AC-3）均已通过，详见 [Phase 0 复盘](retro/phase0.md)。
