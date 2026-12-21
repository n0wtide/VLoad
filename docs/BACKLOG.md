# VLoad 任务与架构地图

待办保存在 [Backlog.md 任务目录](../backlog/tasks/)。按[现行路线图](ROADMAP.md)执行，`next` 列出接下来要做的任务，`later` 表示后续候选，`parked` 保留已搁置的旧想法。原有 phase 标签只说明归属。新需求先登记，完成当前切片后再排期。看板不自动提交、不拉取其他分支。

## 从仓库根目录运行

Windows x64 和 Node.js 24。新工作树首次使用执行 `.\tools\setup-project.ps1`。工具安装在本工作树的 `build/project-map/`，无需全局安装或 API 密钥。

| 命令 | 用途 |
| --- | --- |
| `node tools/project.mjs tasks task list -l next --sort ordinal` | 按顺序查看近期任务。当前先看 TASK-19，再看 TASK-22。 |
| `node tools/project.mjs board` | 本地任务看板，默认端口 6420 |
| `node tools/project.mjs map` | 本地 Groma 架构图，默认端口 4747 |
| `node tools/project.mjs view watch/iOSApp/Storage/PhoneStore.swift` | 定位一个文件，省略路径看项目概览 |
| `node tools/project.mjs tasks` | 只列任务，不扫描代码 |
| `node tools/project.mjs tasks task create "改进收尾页" -l phase-1 --ref watch/WatchApp/WorkoutControls.swift` | 示例，关联源码后可在地图查看任务 |
| `node tools/project.mjs scan` | 按需刷新，无变化直接退出 |
| `node tools/project.mjs rebuild` | 强制重建，例如升级扫描器之后 |

启动看板、地图或查看结构时，比较 Git 管理的源码和未忽略的新文件的内容指纹，记录上次成功扫描的提交。连续提交只扫描最终状态。只改文档或任务不触发扫描。保持网页打开时不会监听变更，重启命令进行刷新。

源码变化时，全量重建本地 `.groma/`，避免保留已删除文件的节点。**不要在生成目录中保存手工标注**。长期设计意图写入[架构说明](ARCHITECTURE.md)，跨设备关系由启动脚本补充。Swift 扫描只提供语法证据，不保证解析动态调用。SQL 迁移不是独立的图节点。

失败时保留上一次地图。进程异常中断时先确认没有其他刷新任务，再检查 `build/project-map/previous` 与 `refresh.lock`。如果只有 previous，恢复为仓库根目录的 .groma 后再清理空锁目录。工具与缓存均可在新工作树重建。
