# Phase 1 Slice 2 规格书：自动认馆、全链路离线同步与 HKWorkoutSession 加固

- **状态**：已完成（2026-12-02 远端双端 CI 与 Watch SE / iPhone 真机端到端验证全部通过）
- **所属阶段**：Phase 1 / Slice 2（打通「自动认馆 + Watch → iPhone → Windows」全链路管子）
- **关联文档**：[Phase 1 路线图](phase1-roadmap.md) · [Slice 1 规格](phase1-slice1-server.md) · [整体骨架 v0.4](../architecture-skeleton.md) · [BACKLOG](../BACKLOG.md)

## 1. 目标（做什么）

1. **自动认馆（单次按需定位 + WGS-84 标准）**：
   - 打开 Watch / iPhone 准备页时自动触发一次 `CLLocationManager.requestLocation()`，点「开始攀岩」时若尚未锁定则补一次（最多等 3 秒，超时不阻塞上墙）。
   - 使用 Haversine 球面距离匹配 `distance <= geofenceRadiusM` 的最近门店（中国大陆地图查询所得 GCJ-02 坐标统一预先转换为 WGS-84 入库）。
   - **命中行为**：顶部锁定对应门店（`brand + branchName`）并自动载入该店色标列表，整场 `Session` 自动绑定该门店 `gymId`，保留 1 秒手动切馆入口。
   - **未命中行为**：提示「**未匹配到附近岩馆**」，下方直接提供两个选项：**1. 手动选馆** / **2. 添加新馆**（附带当前 WGS-84 坐标与色标模板选择）。
2. **首批 18 家真实门店预置（深圳 + 珠海）**：
   - 深圳：岩浪攀岩（博今商务广场）、普岚攀岩（永新汇）、UPPER 4 家（宝安壹方城 / 龙华壹方城 / 南光 / 深康）、香蕉攀岩 9 家（宝安中心 / 卓悦汇 / 华侨城欢乐时光 / 金蝶 / 前海壹方汇 / BANANA+ 嘉乐道 / 后海汇 / 领展中心城 / iN 城市广场）。
   - 珠海：香蕉攀岩 2 家（香洲旺角荟 / 乐士）、方程式攀岩（梅华西路）。
   - 支持后续到店通过 iPhone / Watch 手动新增门店或一键用当前定位校准坐标。
3. **加固 `HKWorkoutSession` 生命周期**：
   - 引入状态机（`idle / starting / running / finishing`）防止结束流程重入。
   - 严格遵循 `stopActivity(with:)` → 等待 `.stopped`（或 4 秒超时兜底）→ `builder.endCollection(withEnd:)` → `builder.finishWorkout()` → `session.end()`，消除 Phase 0 探针 `transaction block failed without an error` 误报。
   - 只收集客观原始指标：`durationSec`、`avgHr`、`maxHr`、`activeKcal`（**不做**最大心率配置及 `hrZones` 5 区间划分，`hrZones` 保持 `null`）。
   - **防丢数兜底**：即使 HealthKit 写入失败，依然封存并投递本地训练场次与攀爬明细。
4. **三段式离线防丢数同步链路**：
   - **Watch 端**：每条测试攀爬记录即时写入本地 JSON 草稿；结束训练进入 `pending-sessions/` Outbox；通过 `WatchConnectivity`（`transferUserInfo` 保底 + `sendMessage` 优先）可靠送达 iPhone；仅当收到 iPhone `applicationContext` 回执（`ackedSessionIds` / `ackedGymIds`）后清理 Outbox。
   - **iPhone 宿主端**：按 UUID 原子落盘到 `ApplicationSupport` 持久化队列（杀掉重开 App 不丢失），立即向 Watch 回传 ACK；并支持局域网自动 / 一键向 Windows 本机服务同步（先建离线新增门店 `POST /api/gyms`，再幂等同步场次 `POST /api/sync/session`）。
5. **Watch 端 Slice 2 轻量验证台**：
   - 在保证原有 `com.ming9od.climbprobe` Bundle ID 与 `com.apple.developer.healthkit` 权限不变的前提下，提供简洁验证界面：展示自动认馆状态/色标、开始训练、快速点记测试攀爬记录（完攀 Flash / 未完攀）与 1 键撤销、结束并同步。

## 2. 范围边界（Out of Scope）

本切片**明确不做**：

- 不做正式版 Watch「全屏背景切色 + 表冠切等级 + 双页两列五项 + 接之前的联动」（留给 Slice 3 `v0.1.0`）；
- 不做爬后完整 sRPE 滑块与伤痛备注 UI（留给 Slice 3，当前结构透传 `srpe`/`notes` 字段）；
- 不做独立热身粒子页（留给 Slice 4）、自定义最大心率 / 心率区间计算、负荷模型与图表（Phase 2）；
- 不修改 Bundle ID 或新增需付费 Apple 开发者账号的 Entitlement（确保 `WatchBridge.exe` 签名及 2026-12-09 AC-4 覆写重签完全兼容）。

## 3. 验收标准（AC）

- [x] **AC-1（双端 CI 门禁全绿）**：`Server & AOCI CI`（run `46899504630`，`ubuntu-latest`）与 `Build Unsigned Watch Companion IPA`（run `46899504315`，`macos-15`）均全绿通过。
- [x] **AC-2（`HKWorkoutSession` 加固真机通过）**：Watch SE 实测开启并结束 47s 模拟攀岩，无 `transaction block failed without an error` 报错，同步载荷实测携带 `durationSec: 47`、`avgHr: 74.7`、`maxHr: 81`、`activeKcal: 0.512`、`hrZones: null`。
- [x] **AC-3（自动认馆 + 未匹配兜底流程）**：预置深圳/珠海 18 家门店 WGS-84 坐标；未命中时双端严格显示「未匹配到附近岩馆」及「1. 手动选馆 / 2. 添加新馆」，离线新增门店（`宿 舍`，`custom-c33650ab9dee`）可自动载入色标并随队列同步建库（室内精度 `>150m` 的漂移坐标已被安全拦截）。
- [x] **AC-4（端到端离线防丢数 + 幂等同步）**：Watch 实测记录 7 条测试明细（5 条有效 + 2 条撤销，Slice 2 临时快捷按钮默认填 `wallAngle = vertical`，正式 5 项仰角选择器留 Slice 3），先建自定义岩馆再幂等落盘 `POST /api/sync/session`；校园网（`SYSU-SECURE-2.4G`）存在 >1400B MTU 黑洞，切个人热点后同步秒通并在 `http://127.0.0.1:8787/` 完整可见。
- [x] **AC-5（索引与文档收尾）**：`tsc --noEmit` 0 错误、`vitest run` 9/9 通过（含 `DefaultGyms.swift` 与 `seed-gyms.json` 一致性校验）、`aoci check --quiet` 与 `verify --json` 退出码 `0`。
