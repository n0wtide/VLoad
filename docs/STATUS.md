# STATUS — 现役状态与交接卡

- **更新日期**　2026-12-21
- **开工入口**　打开 `D:\Pi\watch-app` 的 main，按[开发路线图](ROADMAP.md)开短分支。现役包与真机验收范围不变。
- **开发工具**　[项目地图与任务看板](BACKLOG.md)已替代 AOCI。下文旧版验收记录保留当时的检查结果。
- **当前阶段**　Phase 1 Slice 3 已合入 main，现役包为 v0.1.0。用户确认 79b7f01 配套包真机实测通过。该版本包含手表训练版 bac7f83 与手机端 b8bc4a0。以下专项检查未收到逐项结果。
- **数据范围**　2026-12-21 确认此前记录全部由测试产生，尚无真实训练数据。保留测试样本，后续趋势分析需区分测试与正式训练。
- **路线图 01**　TASK-21 和 TASK-1 已完成。[核对清单、补传规则与备份范围](specs/baseline-history.md)记录了旧工作树去向和隔离库验证。手表补传、旧版迁移与备份合并共用缺口计算，旧档可能重叠时在「数据与备份」提示核对。未改手表交互或清空设备数据。
- **验证**　[服务端 CI](https://github.com/n0wtide/VLoad/actions/runs/50752204641) 通过类型检查和 10 项 Vitest。[9b97674 双端 CI](https://github.com/n0wtide/VLoad/actions/runs/50752501031) 通过规则测试、隔离库测试、布局渲染与 Release 打包。新包尚未装机。

## iPhone 复盘与配套手表

- [集成规格](specs/phone-integration.md)对应 Figma「设计稿1」的八张正式画框。训练、待续、我的使用系统导航，卡片、时间轴与色标按库内记录渲染。先在「我的」请求健康授权，在单场复盘按需读取心率。无样本时保留摘要。
- 支持补录评分、将身体感受写入备注、显式色标映射、纠错、撤回恢复、归档回推与整库恢复预览。完整替换需要再次确认。换包前将整库文件保存在应用外，并确认回读校验成功。
- 本轮复核覆盖 50 个编号测试、单场示例、乱序补传、版本回执和新旧档。修复三处异步断言与数字版本号桥接，补测历史累计、有效条数、导出证据和待续预览。小屏与标准屏静态渲染由 CI 输出 `Phone-layout-preview`。

- iPhone 将训练、历史岩馆色标、尝试纠错与归档写入本机 SQLite。训练可靠入库后向 Watch 发回执，接力条由本机历史计算。
- 首次打开时迁移原 JSON 队列，旧文件保留在 `VLoadiOS`。迁移报告位于 `VLoadiOS/MigrationReports`，导入异常可在训练列表查看。
- 整库 JSON 可从文件 App 导出和恢复。Windows 副本备份默认关闭，原服务地址保留。旧版 Windows 有并发版本覆盖窗口，支持范围以服务端能力为准。
- [Xcode 16.4 构建 79b7f01](https://github.com/n0wtide/VLoad/actions/runs/50596717241) 已通过手表录入、手机规则测试、两端布局渲染与 Release 编译。已复核手机 320 和 393 点组件预览、手表布局、包内双端标识、HealthKit 权限及训练后台模式。[服务端与索引 CI](https://github.com/n0wtide/VLoad/actions/runs/50596721071) 通过类型检查、10 项 Vitest 和 AOCI。
- 自签用 `ClimbProbe-unsigned.ipa` 的 SHA-256 为 `ad923aa62209ae4fce5e921e099395411ffdcd8753a31ce7da115341281cc597`。本地回读与打包日志一致。验收依据见 [Phone-First 蓝图](specs/phase1-ios-phone-first.md) 与[本次审核](specs/phone-integration.md)。

## Watch 训练与收尾

- 已改为短按续磕录新增把数，长按接回实时计数。已过区 500 ms 闭合，600 ms 触发确认。上滑看今日圆环，下滑回指标。左页可结束、暂停或继续、选休息时长和分段。首选时长须确认。
- 训练结束先封存，再评耗能。可跳过或在摘要改分。关闭摘要后只投递原场次的一份最终记录。分段存手表，健康耗能单独重试。超限目录通过文件回推。
- **在用观察**　早期版本留下的两条耗能评分需核对关联状态。按准备页提示更新健康授权，核对两场评分与重启去重。40 mm 真机对照规格逐项验证普通与暂存线短按、滑开与垂腕、表冠、三环跨日超额、休息单次提醒与能耗。分别验证纯本地和已授权训练，断网重启后核对同一场次、最终分值和健康关联。系统是否采用评分计算训练负荷需实测。

## 40 mm 主屏与标签页
- 有效时长在一小时切换格式。空队列时指标下移，首条与末条在返回主屏后过渡。长按已过区显示外围进度，阈值与撤销确认不变。标签保留底部完成，增高五行可见区域。范围与验收见 [Slice 3 规格](specs/phase1-slice3-ui.md)。
- 用户已上手，以下场景尚未逐项验收。分别用完成和左滑返回，检查首次未完攀、最后一条完攀与计数结算。再试长按到点、提前松手、滑开、垂腕打断及恢复。核对亮屏连续性、暂停后跨小时、表冠、镁粉误触、标签底行与完成按钮的边界，记录 SE 续航。

## Watch 稿2 实现进度
- 准备页、训练控制、实时指标、接力条、双页录入和嗑线计数已接入本地草稿与跨场同步。操作见 [Slice 3 规格](specs/phase1-slice3-ui.md)。手机整理本地岩馆与待续线路后推送完整目录。
- 自动检查覆盖 TypeScript 和 Vitest，以及 macOS 构建中的 Swift 草稿、标签、暂停、续磕、撤销、压缩传输和旧草稿兼容测试。
- 网页视觉、热身和 ASCII 背景留待独立迭代。

## Slice 2 历史验收
- 按 [Slice 2 规格](specs/phase1-slice2-sync.md) 打通「自动认馆 + Watch → iPhone 持久化队列 → Windows SQLite」全链路：共享深圳 15 + 珠海 3 共 18 家 WGS-84 门店种子（普岚永新汇与方程式珠海暂用通用 8 色占位，待拍照校准），含 60 秒过期刷新 / `>150m` 精度过滤 / 404 自愈补建。
- 加固 Watch 端 `HKWorkoutSession` 生命周期（`stopActivity` → `.stopped` → `endCollection` → `finishWorkout` → `end` + 闪退恢复），消除 `transaction block failed without an error` 报错；Watch SE + iPhone 实测通过 47s 训练、`74.7/81 BPM`、`0.512 kcal`、`5 active / 7 total` 明细及离线新建岩馆（`宿 舍`）先建后同步（手机热点绕过 `SYSU-SECURE-2.4G` >1400B MTU 黑洞）。
- 门禁与 CI 全绿：`tsc --noEmit` 0 错误、`vitest run` **9/9** 通过、`aoci check --quiet` 退出码 `0`；GitHub Actions `Server & AOCI CI`（`46899504630`）与 `Build Unsigned Watch Companion IPA`（`46899504315`）均全绿。

## 遗留与顺手优化项
- **Phase 0 AC-4（7 天覆盖重签，非阻塞）**：首次带 HealthKit 签名时间 `2026-12-02 ~14:15`；原 Phase 0 本地 IPA 已被同 Bundle ID（`com.ming9od.climbprobe`）的 Slice 2 包覆盖（原始归档仍在 GitHub Actions 保留 30 天），原计划 `2026-12-09` 到期，结果待核实。可用同包名 IPA + 补丁版 `WatchBridge.exe` 覆盖重签核验 7 天续签。
- **小优化待办**：`server/src/index.ts` 启动打印 LAN IPv4 时过滤 `FlClash` / `Radmin VPN` 等虚拟网卡（已登记至 [BACKLOG.md](BACKLOG.md)）。

## 下一步
1. [02 语音复盘](plans/02-recap.md)　TASK-19 先支持本地手记和跨场补述，再接入口述整理，将确认过的内容关联到训练和线路。
2. [03 同馆成长与训练投入](plans/03-trends.md)　TASK-22 串起线路履历，按同馆同档比较选线、完攀和尝试投入，关联当场感受与后续恢复。

**在用观察**　短按、误触、表冠和离线跨场续磕见[训练规格](specs/watch-training.md)。换包前导出整库并验证回读。继续观察超限目录、回执、撤回恢复与心率缺测。

## 既往验收
- [Slice 1](specs/phase1-slice1-server.md)（AC-1 ~ AC-5）与 Phase 0（AC-1 ~ AC-3）均已通过，详见 [Phase 0 复盘](retro/phase0.md)。
