# STATUS — 现役状态与交接卡

- **更新日期**　2026-12-18
- **当前阶段**　Phase 1 Slice 3。手表体验基线 `dca199d` 已获用户真机反馈。下一版在本地 `codex/watch-training` 完成规格交接，尚未开发，未合并、未发布。

## 下一版 Watch 交接

- **入口**　从 `codex/watch-se-polish` 的 `2cc69b2` 建立本地交接分支，继承自 `6b07737`。交接时 `watch/` 与 `dca199d` 树对象相同，未生成新 IPA。不要在其他分支的工作区接续。
- **真机反馈**　用户认可主页、录入和整体手感，报告轻点未完攀线路会误入实时计数。当前 `selectLine` 对已暂存计数走计数分支，普通短按与长按竞争仍需复现。目标为短按输入增量，6 把再记 4 把累计 10，长按才计数。
- **已定、待实现**　[下一版验收规格](specs/watch-training.md) 集中记录续磕、撤回、纵向圆环、四胶囊、休息、轻量分段、耗能评级、摘要与双端保存要求。首次轻点休息先选时长。分段只短暂回显上一段，不占整屏。新规格覆盖旧规格中相冲突的部分。
- **范围**　保留手表之外的应用、协议和签名配置。手机收尾与复盘另行安排。新功能均无构建或真机通过结论。

## 40 mm 主屏与标签页
- 有效时长在一小时切换格式。空队列时指标下移，首条与末条在返回主屏后过渡。长按已过区显示外围进度，阈值与撤销确认不变。标签保留底部完成，增高五行可见区域。范围与验收见 [Slice 3 规格](specs/phase1-slice3-ui.md)。
- [macOS 构建 #50262237336](https://github.com/n0wtide/VLoad/actions/runs/50262237336) 对应 `dca199d`。Xcode 16.4 通过秒表、手势、录入及续磕回归，产出两种尺寸的 SwiftUI 静态预览和配套 IPA。手表与手机打包结构检查通过。
- 用户已上手，以下场景尚未逐项验收。分别用完成和左滑返回，检查首次未完攀、最后一条完攀与计数结算。再试长按到点、提前松手、滑开、垂腕打断及恢复。核对亮屏连续性、暂停后跨小时、表冠、镁粉误触、标签底行与完成按钮的边界，记录 SE 续航。

## Watch 稿2 实现进度
- 准备页、训练控制、实时指标、接力条、双页录入和嗑线计数已接入本地草稿与跨场同步。操作见 [Slice 3 规格](specs/phase1-slice3-ui.md)。手机沿用「拉取岩馆并推给手表」，同时拉取待续线路。先更新 Windows 后端，再拉取。
- 自动检查覆盖 TypeScript 和 Vitest，以及 macOS 构建中的 Swift 草稿、标签、暂停、续磕、撤销、压缩传输和旧草稿兼容测试。真机触控、表冠、垂腕、HealthKit 霸屏及双端接力仍待验收。
- iPhone 收尾卡、旧线归档、手机及网页视觉改版尚未交付。热身和 ASCII 背景独立迭代。

## Slice 2 历史验收
- 按 [Slice 2 规格](specs/phase1-slice2-sync.md) 打通「自动认馆 + Watch → iPhone 持久化队列 → Windows SQLite」全链路：共享深圳 15 + 珠海 3 共 18 家 WGS-84 门店种子（普岚永新汇与方程式珠海暂用通用 8 色占位，待拍照校准），含 60 秒过期刷新 / `>150m` 精度过滤 / 404 自愈补建。
- 加固 Watch 端 `HKWorkoutSession` 生命周期（`stopActivity` → `.stopped` → `endCollection` → `finishWorkout` → `end` + 闪退恢复），消除 `transaction block failed without an error` 报错；Watch SE + iPhone 实测通过 47s 训练、`74.7/81 BPM`、`0.512 kcal`、`5 active / 7 total` 明细及离线新建岩馆（`宿 舍`）先建后同步（手机热点绕过 `SYSU-SECURE-2.4G` >1400B MTU 黑洞）。
- 门禁与 CI 全绿：`tsc --noEmit` 0 错误、`vitest run` **9/9** 通过、`aoci check --quiet` 退出码 `0`；GitHub Actions `Server & AOCI CI`（`46899504630`）与 `Build Unsigned Watch Companion IPA`（`46899504315`）均全绿。

## 遗留与顺手优化项
- **Phase 0 AC-4（7 天覆盖重签，非阻塞）**：首次带 HealthKit 签名时间 `2026-12-02 ~14:15`；原 Phase 0 本地 IPA 已被同 Bundle ID（`com.ming9od.climbprobe`）的 Slice 2 包覆盖（原始归档仍在 GitHub Actions 保留 30 天），原计划 `2026-12-09` 到期，结果待核实。可用同包名 IPA + 补丁版 `WatchBridge.exe` 覆盖重签核验 7 天续签。
- **小优化待办**：`server/src/index.ts` 启动打印 LAN IPv4 时过滤 `FlClash` / `Radmin VPN` 等虚拟网卡（已登记至 [BACKLOG.md](BACKLOG.md)）。

## 下一步
1. 下一位开发者按[训练与收尾规格](specs/watch-training.md)实现并运行 CI，取得新 IPA 和渲染后再签装，确认 40 mm 真机上系统时间与标签不重叠，短按 4 不误触扩展列，双选只写入一条。验证暂停时长、结束确认和镁粉误触。
2. 第一场记未完攀并同步，第二场用同一岩馆的接力条续磕，核对 Windows 的 `1把(续)`。再离线重复，测试回执期间队列不丢失。
3. 完成 iPhone 收尾卡与归档并通过切片验收后再合并、打版本标签。

## 既往验收
- [Slice 1](specs/phase1-slice1-server.md)（AC-1 ~ AC-5）与 Phase 0（AC-1 ~ AC-3）均已通过，详见 [Phase 0 复盘](retro/phase0.md)。
