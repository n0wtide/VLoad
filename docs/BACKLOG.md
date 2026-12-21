# VLoad 任务与架构地图

待办保存在 [Backlog.md 任务目录](../backlog/tasks/)。按[现行路线图](ROADMAP.md)执行，`next` 对应前三份计划书，`later` 表示后续候选，`parked` 保留已搁置的旧想法。原有 phase 标签只说明归属。新需求先登记，完成当前切片后再排期。看板不自动提交、不拉取其他分支。

## 从仓库根目录运行

Windows x64 和 Node.js 24。新工作树首次使用执行 `.\tools\setup-project.ps1`。工具安装在本工作树的 `build/project-map/`，无需全局安装或 API 密钥。

| 命令 | 用途 |
| --- | --- |
| `node tools/project.mjs tasks task list -l next --sort ordinal` | 按顺序查看近期任务。项目归位见已完成的 TASK-21，补传核验见 TASK-1。 |
| `node tools/project.mjs board` | 本地任务看板，默认端口 6420 |
| `node tools/project.mjs map` | 本地 Groma 架构图，默认端口 4747 |
| `node tools/project.mjs view watch/iOSApp/Storage/PhoneStore.swift` | 定位一个文件，省略路径看项目概览 |
| `node tools/project.mjs tasks` | 只列任务，不扫描代码 |
| `node tools/project.mjs tasks task create "改进收尾页" -l phase-1 --ref watch/WatchApp/WorkoutControls.swift` | 示例，关联源码后可在地图查看任务 |
| `node tools/project.mjs scan` | 按需刷新，无变化直接退出 |
| `node tools/project.mjs rebuild` | 强制重建，例如升级扫描器之后 |

启动看板、地图或查看结构时，比较 Git 管理的源码和未忽略的新文件的内容指纹，记录上次成功扫描的提交。连续提交只扫描最终状态。只改文档或任务不触发扫描。保持网页打开时不会监听变更，重启命令进行刷新。

源码变化时，全量重建本地 `.groma/`，避免保留已删除文件的节点。**不要在生成目录中保存手工标注**。长期设计意图写入[架构说明](architecture-skeleton.md)，跨设备关系由启动脚本补充。Swift 扫描只提供语法证据，不保证解析动态调用。SQL 迁移不是独立的图节点。

失败时保留上一次地图。进程异常中断时先确认没有其他刷新任务，再检查 `build/project-map/previous` 与 `refresh.lock`。如果只有 previous，恢复为仓库根目录的 .groma 后再清理空锁目录。工具与缓存均可在新工作树重建。

## 迁移前已完成的事项（历史记录）

- [x] 真机验收已实现的 `HKWorkoutSession` 结束时序，核对苹果健康写入、同步指标及错误回调。（Slice 2 已于 2026-12-02 在 Watch SE 真机通过 `47s` 验证）
- [x] 启用 `AOCI`（AI-Oriented Cognition Infrastructure）索引代码与数据库 Schema，并在 CI 加入新鲜度检查（`v0.1.1` 已启用并接入 `server-ci.yml`；SQLite DDL `server/migrations/0001_init.sql` 已索引于 `aoci.code.txt`）
- [x] 初始化 TypeScript + Node.js + Hono + SQLite + Vitest 本机后端与数据库迁移框架
- [x] 设计并定稿「接之前的」选中历史未完攀线路的交互闭环（已在 Slice 3 定稿为主屏底部表冠续磕队列 + 锁色直选把数）
- [x] 真机验收已实现的 Watch → iPhone → Windows 离线恢复和幂等重推，以及自动认馆与坐标校准。（Slice 2 已于 2026-12-02 验证通过）
