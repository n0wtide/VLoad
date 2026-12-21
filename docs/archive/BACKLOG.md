# 历史看板

现行任务见[任务与架构地图](../BACKLOG.md)。

## 迁移前已完成的事项（历史记录）

- [x] 真机验收已实现的 `HKWorkoutSession` 结束时序，核对苹果健康写入、同步指标及错误回调。（Slice 2 已于 2026-12-02 在 Watch SE 真机通过 `47s` 验证）
- [x] 启用 `AOCI`（AI-Oriented Cognition Infrastructure）索引代码与数据库 Schema，并在 CI 加入新鲜度检查（`v0.1.1` 已启用并接入 `server-ci.yml`；SQLite DDL `server/migrations/0001_init.sql` 已索引于 `aoci.code.txt`）
- [x] 初始化 TypeScript + Node.js + Hono + SQLite + Vitest 本机后端与数据库迁移框架
- [x] 设计并定稿「接之前的」选中历史未完攀线路的交互闭环（已在 Slice 3 定稿为主屏底部表冠续磕队列 + 锁色直选把数）
- [x] 真机验收已实现的 Watch → iPhone → Windows 离线恢复和幂等重推，以及自动认馆与坐标校准。（Slice 2 已于 2026-12-02 验证通过）
