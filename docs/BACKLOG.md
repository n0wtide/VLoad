# BACKLOG — 需求防火墙（后续阶段蓄水池）

> **规则**：当前 Phase 推进过程中冒出的任何新想法、美化或扩展能力，一律先登记在这里，**严禁中途插队**进当前正在实现的垂直切片。

## Phase 1 待办
- [x] 真机验收已实现的 `HKWorkoutSession` 结束时序，核对苹果健康写入、同步指标及错误回调。（Slice 2 已于 2026-12-02 在 Watch SE 真机通过 `47s` 验证）
- [x] 启用 `AOCI`（AI-Oriented Cognition Infrastructure）索引代码与数据库 Schema，并在 CI 加入新鲜度检查（`v0.1.1` 已启用并接入 `server-ci.yml`；SQLite DDL `server/migrations/0001_init.sql` 已索引于 `aoci.code.txt`）
- [x] 初始化 TypeScript + Node.js + Hono + SQLite + Vitest 本机后端与数据库迁移框架
- [x] 设计并定稿「接之前的」选中历史未完攀线路的交互闭环（已在 Slice 3 定稿为主屏底部表冠续磕队列 + 锁色直选把数）
- [ ] 手表独立热身界面：5 条进度条依次填满 + 粒子流动渐变背景（按时间单调推进）
- [ ] 手表主记录交互：纯黑背景 + `GradeAmbientBackground` 难度色光晕 + 无顶栏动态状态位 + 表冠唯一切色 + 双页高频 5 键 + 即时落盘 + 可逆撤销
- [x] 真机验收已实现的 Watch → iPhone → Windows 离线恢复和幂等重推，以及自动认馆与坐标校准。（Slice 2 已于 2026-12-02 验证通过）
- [ ] 通过现场照片校准普岚永新汇与方程式珠海的占位色标。
- [ ] `server/src/index.ts` 启动打印 LAN IPv4 时过滤 `FlClash` / `Radmin VPN` 等虚拟网卡，优先显示真实 Wi-Fi / 热点地址。
- [ ] 爬后 sRPE（1–10）收尾卡。
- [ ] Watch 背景微纹理升级：将 `GradeAmbientBackground` 升级为远观氛围色雾、近看高密度 ASCII 点阵 / 粒子流场纹理（可与独立热身页粒子流动渐变统一打磨）。
- [ ] Watch 训练主屏新增「距上条休息计时（Rest Timer）」（基于最近一条 `recordedAt` 计算，AOD 下低功耗展示）。
- [ ] Watch 训练中基于岩馆电子围栏的「离馆防忘关训练」震动提醒。
- [ ] iPhone 端爬后 15 分钟黄金窗口 sRPE 本地通知直达 `PostClimbSheet`（已填自动取消）与单条明细爬后纠错。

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
