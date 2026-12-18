# STATUS — 现役状态与交接卡

- **更新日期**：2026-12-18
- **当前阶段**：Phase 1 Slice 3，手表交互分支 `feat/watch-flow` 基于 `feat/slice3-watch-ui` 的 `49ee0fb`，未合并、未发布。

## Watch 交互打磨
- 准备页、训练控制、实时指标、接力条、双页录入和嗑线计数已接入本地草稿与跨场同步。操作见 [Slice 3 规格](specs/phase1-slice3-ui.md)。手机沿用「拉取岩馆并推给手表」，同时拉取待续线路。先更新 Windows 后端，再拉取。
- 亮屏时主屏在一小时内显示分、秒和百分秒，满一小时改为时分秒。时长数字同字号、固定位置，主屏轻点上半屏、左滑或双指互点记新线。心率下方整行显示已过数、撤回图标和竖排分色统计，长按进度沿外框描边。没有待续线时收起底条，首次记录未完攀后回主屏再弹入。标签页左上回改，右上完成。
- [手表构建 `aa0b0ca`](https://github.com/n0wtide/VLoad/actions/runs/50229803615) 通过计时、手势、草稿、续磕和旧档测试。本地类型检查与 Vitest 10/10 通过。已核对两种表盘尺寸的 28 个预览，以及配套 IPA 的 SHA-256、配套标识、HealthKit 权限和训练后台模式。布局图基于模拟记录，真机触感和帧率仍待验证。
- 此分支的 iPhone、服务端与数据格式沿用原手表分支。手机收尾卡和复盘预研未纳入本次构建。

## Slice 2 历史验收
- 按 [Slice 2 规格](specs/phase1-slice2-sync.md) 打通「自动认馆 + Watch → iPhone 持久化队列 → Windows SQLite」全链路：共享深圳 15 + 珠海 3 共 18 家 WGS-84 门店种子（普岚永新汇与方程式珠海暂用通用 8 色占位，待拍照校准），含 60 秒过期刷新 / `>150m` 精度过滤 / 404 自愈补建。
- 加固 Watch 端 `HKWorkoutSession` 生命周期（`stopActivity` → `.stopped` → `endCollection` → `finishWorkout` → `end` + 闪退恢复），消除 `transaction block failed without an error` 报错；Watch SE + iPhone 实测通过 47s 训练、`74.7/81 BPM`、`0.512 kcal`、`5 active / 7 total` 明细及离线新建岩馆（`宿 舍`）先建后同步（手机热点绕过 `SYSU-SECURE-2.4G` >1400B MTU 黑洞）。
- 门禁与 CI 全绿：`tsc --noEmit` 0 错误、`vitest run` **9/9** 通过、`aoci check --quiet` 退出码 `0`；GitHub Actions `Server & AOCI CI`（`46899504630`）与 `Build Unsigned Watch Companion IPA`（`46899504315`）均全绿。

## 遗留与顺手优化项
- **Phase 0 AC-4（7 天覆盖重签，非阻塞）**：首次带 HealthKit 签名时间 `2026-12-02 ~14:15`；原 Phase 0 本地 IPA 已被同 Bundle ID（`com.ming9od.climbprobe`）的 Slice 2 包覆盖（原始归档仍在 GitHub Actions 保留 30 天），原计划 `2026-12-09` 到期，结果待核实。可用同包名 IPA + 补丁版 `WatchBridge.exe` 覆盖重签核验 7 天续签。
- **小优化待办**：`server/src/index.ts` 启动打印 LAN IPv4 时过滤 `FlClash` / `Radmin VPN` 等虚拟网卡（已登记至 [BACKLOG.md](BACKLOG.md)）。

## 下一步
1. 在 40 mm 表上轻点主屏上半屏录入第一条未完攀，核对标签页五行和顶部两个入口。完成回主屏时观察千卡与心率并排、底条弹入。完攀最后一条后观察底条收回、指标分行和已过数。按住「已过」检查手指外能否看见描边、滑开能否取消及松手前是否弹确认。长按 4、未完攀的 5 和接力条仍应到时触发，松手不补录。
2. 从按钮上横滑、半途折返、斜向滑开，检查不误记、不误暂停。快速双选仅生成一条，补标签后回改同一条。核对慢转表冠、沾粉、垂腕唤醒、暂停扣时、结束二次确认和 HealthKit 霸屏。
3. 第一场记未完攀并同步，第二场用同一岩馆的接力条续磕，核对 Windows 的 `1把(续)`。再离线重复，测试回执期间队列不丢失。
4. 完成 iPhone 收尾卡与归档并通过切片验收后再合并、打版本标签。

## 既往验收
- [Slice 1](specs/phase1-slice1-server.md)（AC-1 ~ AC-5）与 Phase 0（AC-1 ~ AC-3）均已通过，详见 [Phase 0 复盘](retro/phase0.md)。
