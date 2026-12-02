# BACKLOG — 需求防火墙（后续阶段蓄水池）

> **规则**：当前 Phase 推进过程中冒出的任何新想法、美化或扩展能力，一律先登记在这里，**严禁中途插队**进当前正在实现的垂直切片。

## Phase 1 待办（Phase 0 核心闭环已通过，就绪启动）
- [ ] 加固手表端 `HKWorkoutSession` 结束时序（`stopActivity` → `endCollection` → `finishWorkout` → `end`）并消除 `finishWorkout` 回调误报 `transaction block failed without an error`
- [x] 启用 `AOCI`（AI-Oriented Cognition Infrastructure）索引代码与数据库 Schema，并在 CI 加入新鲜度检查（`v0.1.1` 已启用并接入 `server-ci.yml`；SQLite DDL `server/migrations/0001_init.sql` 已索引于 `aoci.code.txt`）
- [x] 初始化 TypeScript + Node.js + Hono + SQLite + Vitest 本机后端与数据库迁移框架
- [ ] 设计并定稿「接之前的」选中历史未完攀线路进入 Page 2 时的把数与完攀标记微交互
- [ ] 手表独立热身界面：5 条进度条依次填满 + 粒子流动渐变背景（按时间单调推进）
- [ ] 手表主记录交互：全屏等级背景色 + 表冠切换 + 双页两列五项 + 即时落盘 + 顶部 1 键撤销
- [ ] 手表 `WatchConnectivity` → iPhone 宿主持久化队列 → 局域网 HTTP 幂等同步至 Windows SQLite
- [ ] 爬后 sRPE（1–10）收尾卡 & 本机最简数据核对 Web 页

## Phase 2（负荷大脑与伤病闭环）
- [ ] 岩馆（`Gym`）管理与跨馆硬度校准偏移量
- [ ] 轨道 1：全身综合负荷（`sRPE × 时长` + 心率参考）与 ACWR（7 天 / 28 天比值）预警
- [ ] 轨道 2：局部部位机械负荷（仰角 × 把数 × 等效难度 × 细分技术部位权重矩阵）
- [ ] 伤病档案与日常极简痛感滑块追踪（归 0 结案 + 负荷联动降载建议）
- [ ] Web 复盘可视化看板（趋势红绿灯、部位疲劳盘、等级金字塔、风格完攀分布）

## Phase 3（长期扩展）
- [ ] 满意线路视频挂载与多把同帧对比播放
- [ ] 独立热身界面升级：结合实时心率与时间综合驱动粒子渐变与进度
- [ ] 接入 Apple Health 睡眠时长 / 静息心率 / HRV 辅助恢复评估
- [ ] 爬后 15 秒语音吐槽 AI 转结构化补录入口
- [ ] 独立 Python 姿态/重心分析插件（MediaPipe / OpenCV）
