# 01 开发入口与历史补传

范围覆盖 TASK-21 与 TASK-1。先核验安装包、各工作树及未提交内容，保全差异后把 main 交回根目录。再用隔离库对照手表收件和备份合并，统一旧累计缺口的扣减、历史查询与待续回推。

不改手表页面、训练流程或个人库，不清理旧工作树，不引入复盘和趋势功能。

## 验收

- 记录九个工作树的成果去向、恢复办法和包对应版本。在根目录验证看板、地图和服务端测试。
- 同线的历史补传只抵扣快照范围内的缺口，重复不变，后续新增照计。不能归属时保留证据并提示核对。
- 验证批量与逐场、撤回恢复、纠错、导出回读、重复合并、整库替换及坏档保护。明确备份边界与未验证项。

## 工作树核对（2026-12-21）

核对起点为本地 main 的 `94fc9fe`。现役未签名 IPA 位于 `build/79b7f01/`，实测 SHA-256 与[验收记录](../STATUS.md)一致。`79b7f01`、标签 v0.1.0（`7fc7011`）和核对起点的 watch、server 目录没有差异。本次补传修复需另行构建，不能沿用旧包验收结论。

| 原工作树和提交 | 差异及去向 |
| --- | --- |
| 根目录 climb-interaction · f55ff71 | 表盘计时、分档计数、标签和撤销交互见下行。未提交的 /neat 条件已在主线协作宪章体现，架构末行只改此引用。AOCI 按需预读说明、基线和索引留档。根目录已接回 main。 |
| watch-dashboard-balance · b822bd3 | 包含 f55ff71。逐项核对 TrainingDashboard、RecordingGrid、长按及预览。现役已有空队列布局、分档计数、长按反馈，沿用训练版的底部完成按钮和圆环页。旧版顶栏完成、百分秒布局及描边方案留在分支。 |
| 两个 Antigravity fork · 5fc39cd | 12-08 与 12-10 的六个未提交文件逐字节相同。主线已含 /api/problems、核对页和测试，并扩展 attempt_count。四页横滑草案和旧待办保留在各自副本。 |
| watch-se-polish · 2cc69b2 | 40 mm 布局修订已在训练版祖先中，交互取后续真机版。 |
| watch-training · bac7f83 | 训练控制、封存、耗能和摘要已在主线。WatchApp 仅草稿、交互和同步存储三文件有后续调整，保留集成版回执。 |
| ios-phone-first · 15bdde1 | 手机优先规格已收入 docs/specs/phase1-ios-phone-first.md。 |
| ios-phone-first-backend · b8bc4a0 | SQLite、编辑、导入导出与摘要刷新已集成，手机页面和历史查询沿用后续版本。 |
| phone-integration · 94fc9fe | 原 main 工作树保留给本次短分支，日常打开 D:\Pi\watch-app。 |

另查未挂工作树的 finish-sync 和 training-review。旧收尾表单由手机复盘覆盖，Windows 的版本保护、日志和网页分析仍在 `codex/training-review`（a44900c，含迁移 0004/0005），保留独立评估，避免改变现役可选备份库。

本机 `build/baseline-01/` 下按原目录名保留三份未提交文件及各自的 SHA256.txt。根目录另有 stash `52009df`，如需还原，在 f55ff71 的独立工作树执行 `git stash apply 52009df`。两个 fork 原件与所有旧分支仍在。副本未提交，清理 build 前须移出。
