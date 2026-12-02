# Phase 1 Slice 1 规格书：本机 TS 后端、SQLite 核心表、幂等同步与 CI 升级

- **状态**：已完成（2026-12-02 AC-1 ~ AC-5 本地与远端 CI 全绿，已合并 main）
- **所属阶段**：Phase 1 / Slice 1（搭好「收数据的桶」）
- **关联文档**：[Phase 1 路线图](phase1-roadmap.md) · [整体骨架 v0.4](../architecture-skeleton.md) · [BACKLOG](../BACKLOG.md)

## 1. 目标（做什么）

本切片只做「收数据的桶」与自动化防回归底座，具体交付以下 5 项：

1. **初始化 `server/` 工程**：采用 `TypeScript + Node.js 24 + npm + Hono + node:sqlite + Zod + Vitest`，建立清晰的目录、类型检查与测试脚本。
2. **建立 SQLite 4 张核心表与迁移框架**：实现 `schema_migrations` 有序 SQL 迁移执行器，建立 `gyms`、`sessions`、`boulder_problems`、`climb_attempts` 4 张表及外键/枚举约束。
3. **单店粒度预置岩馆 Seed**：按「**1 行 = 1 家物理门店**」建模（含 `brand` + `branch_name` + 独立经纬度坐标 + 独立 `hardness_offset` + 独立 `grade_bands_json`），确保连锁品牌（Upper、香蕉攀岩）不同门店之间**绝不强制共用同一硬度校准与色标**。
4. **幂等同步与核对能力**：
   - 实现单事务幂等同步接口 `POST /api/sync/session`（按客户端 UUID 对场次、线路、把数做 Upsert）；
   - 提供岩馆查询与维护接口（`GET /api/gyms`、`POST /api/gyms`、`PUT /api/gyms/:id`）、场次读取接口（`GET /api/sessions`、`GET /api/sessions/:id`）及健康检查（`GET /api/health`）；
   - 提供零构建工具的服务端渲染最简核对页 `GET /`，可直观查看预置岩馆色标、场次摘要（时长、心率、sRPE）与线路/把数明细。
5. **启用索引与升级 GitHub CI**：
   - 接入 `AOCI`（已选定方案 A：官方 `aoci-spec/aoci-code` 二进制）维护代码与 SQLite Schema 索引；
   - 新增 `.github/workflows/server-ci.yml`（`ubuntu-latest` + Node 24），自动执行 `npm ci`、`tsc --noEmit`、`vitest run` 与索引新鲜度检查；
   - 为 `.github/workflows/build-unsigned-ipa.yml` 增加 `paths` 过滤（`watch/**` 与 `.github/workflows/build-unsigned-ipa.yml`，保留 `workflow_dispatch`），避免修改后端或文档时消耗 `macos-15` 额度。

## 2. 范围边界（Out of Scope）

本切片**坚决不做**：

- 不改动 `watch/` 端 Swift 代码（`WatchConnectivity`、iOS/Watch 自动地理围栏认馆、双页四点交互、独立热身页、`HKWorkoutSession` 结束时序加固均属于 Slice 2–4）；
- 不实现 Phase 2 负荷计算公式（ACWR、局部肌腱/滑车机械负荷矩阵、伤病档案与打卡表/UI）及重型前端 SPA / 可视化图表看板；
- 不做用户鉴权、公网部署或云端托管（仅限 Windows 本机与家庭局域网自用）。

## 3. 核心数据模型与约束（SQLite 4 表 + 迁移表）

### 3.1 `schema_migrations`（迁移记录表）

| 字段 | 类型与约束 | 说明 |
| --- | --- | --- |
| `version` | `TEXT PRIMARY KEY` | 迁移版本号（如 `0001_init`） |
| `applied_at` | `TEXT NOT NULL` | 执行时间（ISO 8601 UTC） |

### 3.2 `gyms`（岩馆门店表）

> **核心原则**：**1 行 = 1 家物理门店**。连锁品牌仅在新建分店时可复用基础色标模板，每家具体门店各自持有独立的经纬度坐标、可选色标覆盖与独立的 `hardness_offset`（跨馆/跨店硬度校准偏移量），严禁把连锁同品牌所有门店混为一谈。

| 字段 | 类型与约束 | 说明 |
| --- | --- | --- |
| `id` | `TEXT PRIMARY KEY` | 稳定门店 ID（如 `yanlang`、`upper-template`、后续具体门店 slug/UUID） |
| `name` | `TEXT NOT NULL` | 展示全称（如 `岩浪`、`Upper 攀岩（XX店）`） |
| `brand` | `TEXT` | 所属品牌/连锁名（独立馆可为 `NULL` 或同名） |
| `branch_name` | `TEXT` | 分店名 / 模板标识 |
| `latitude` | `REAL` | 门店纬度（Slice 2 自动认馆匹配用，未录入前可为 `NULL`） |
| `longitude` | `REAL` | 门店经度 |
| `geofence_radius_m` | `INTEGER NOT NULL DEFAULT 250` | 进馆匹配半径（米） |
| `grade_bands_json` | `TEXT NOT NULL` | JSON 数组：色标顺序、展示名、十六进制色值、对应 V 级区间与名义 V 值 |
| `hardness_offset` | `REAL NOT NULL DEFAULT 0.0` | 该门店相对基准的硬度校准偏移（如 `+0.5` / `-0.5`） |
| `notes` | `TEXT` | 门店备注（如定线风格、待补全色标提示） |
| `created_at` | `TEXT NOT NULL` | 创建时间（ISO 8601） |
| `updated_at` | `TEXT NOT NULL` | 更新时间（ISO 8601） |

### 3.3 `sessions`（单次训练场次表）

| 字段 | 类型与约束 | 说明 |
| --- | --- | --- |
| `id` | `TEXT PRIMARY KEY` | 客户端生成的 UUID |
| `gym_id` | `TEXT NOT NULL REFERENCES gyms(id)` | 所属门店 |
| `started_at` | `TEXT NOT NULL` | 开始时间（ISO 8601） |
| `ended_at` | `TEXT` | 结束时间 |
| `duration_sec` | `INTEGER` | 有效攀爬时长（秒） |
| `warmup_duration_sec` | `INTEGER` | 可选热身时长（秒） |
| `avg_hr` | `REAL` | 平均心率（BPM） |
| `max_hr` | `REAL` | 峰值心率（BPM） |
| `active_kcal` | `REAL` | 活动消耗千卡 |
| `hr_zones_json` | `TEXT` | 心率区间分布 JSON |
| `srpe` | `INTEGER CHECK (srpe IS NULL OR (srpe >= 1 AND srpe <= 10))` | 爬后主观疲劳度（1–10） |
| `notes` | `TEXT` | 场次备注 / 痛感备注 |
| `source` | `TEXT NOT NULL DEFAULT 'watch'` | 数据来源（如 `watch` / `manual` / `sim`） |
| `sync_version` | `INTEGER NOT NULL DEFAULT 1` | 同步版本号，便于后续增量演进 |
| `created_at` | `TEXT NOT NULL` | 创建时间 |
| `updated_at` | `TEXT NOT NULL` | 更新时间 |

### 3.4 `boulder_problems`（抱石线路 / 死磕线表）

> 承载单条线路固有属性；跨场次「接之前的」复用同一个客户端 UUID `id`，避免重复建线。

| 字段 | 类型与约束 | 说明 |
| --- | --- | --- |
| `id` | `TEXT PRIMARY KEY` | 客户端生成的 UUID |
| `gym_id` | `TEXT NOT NULL REFERENCES gyms(id)` | 所属门店 |
| `grade_code` | `TEXT NOT NULL` | 色标代号（对应门店 `grade_bands_json`） |
| `grade_label` | `TEXT NOT NULL` | 展示名称（如 `红` / `V4-V5`） |
| `nominal_v` | `REAL` | 名义 V 级数值（如 `4.5`） |
| `effective_v` | `REAL` | 校准后等效 V 级 |
| `wall_angle` | `TEXT NOT NULL CHECK (wall_angle IN ('slab', 'vertical', 'slight_overhang', 'steep_overhang', 'roof'))` | 墙体仰角（5 选 1） |
| `styles_json` | `TEXT NOT NULL DEFAULT '[]'` | JSON 数组，至多 2 项（见词表映射） |
| `techniques_json` | `TEXT NOT NULL DEFAULT '[]'` | JSON 数组，至多 2 项（见词表映射） |
| `status` | `TEXT NOT NULL DEFAULT 'projecting' CHECK (status IN ('sent', 'projecting', 'archived'))` | 线路当前状态 |
| `first_seen_at` | `TEXT NOT NULL` | 首次记录时间 |
| `created_at` | `TEXT NOT NULL` | 创建时间 |
| `updated_at` | `TEXT NOT NULL` | 更新时间 |

### 3.5 `climb_attempts`（单场攀爬记录表）

| 字段 | 类型与约束 | 说明 |
| --- | --- | --- |
| `id` | `TEXT PRIMARY KEY` | 客户端生成的 UUID |
| `session_id` | `TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE` | 所属训练场次 |
| `problem_id` | `TEXT NOT NULL REFERENCES boulder_problems(id)` | 对应抱石线路 |
| `attempt_bucket` | `TEXT NOT NULL CHECK (attempt_bucket IN ('flash', '2', '3', '4', '5', '6', '7', 'gt7', 'project'))` | 把数 / 状态 |
| `result` | `TEXT NOT NULL CHECK (result IN ('sent', 'unfinished'))` | 本次结果（完攀 / 未完攀） |
| `is_continuation` | `INTEGER NOT NULL DEFAULT 0 CHECK (is_continuation IN (0, 1))` | 是否接续历史未完攀线路 |
| `recorded_at` | `TEXT NOT NULL` | 手表端点击落盘时间戳（对齐心率轴） |
| `undone_at` | `TEXT` | 顶部 1 键撤销的软撤回时间（非空表示已撤销） |
| `created_at` | `TEXT NOT NULL` | 创建时间 |
| `updated_at` | `TEXT NOT NULL` | 更新时间 |

### 3.6 固化词表与数据库枚举映射

| 维度 | 骨架中文词表（[architecture-skeleton.md](../architecture-skeleton.md#L102-L107)） | SQLite 存储枚举 |
| --- | --- | --- |
| **把数 / 状态** | `Flash` / `2` / `3` / `4` / `5` / `6` / `7` / `>7` / `未完攀` | `flash` / `2` / `3` / `4` / `5` / `6` / `7` / `gt7` / `project` |
| **墙体仰角** | `Slab` / `直壁` / `小仰角` / `大仰角` / `屋檐` | `slab` / `vertical` / `slight_overhang` / `steep_overhang` / `roof` |
| **大致风格（0–2 项）** | `协调` / `平衡` / `力量` / `技巧` / `耐力` | `coordination` / `balance` / `power` / `technique` / `endurance` |
| **细分抓握 / 发力（0–2 项）** | `crimp` / `sloper` / `pinch` / `肩背` / `tension` | `crimp` / `sloper` / `pinch` / `shoulder_back` / `tension` |

## 4. 预置岩馆 Seed 方案（含色标复核说明）

预置数据统一存放在可随时编辑的 `server/src/db/seed-gyms.json` 中（启动迁移/初始化时按 `id` 幂等写入，后续也可直接通过 `POST /api/gyms` 与 `PUT /api/gyms/:id` 增改分店或色标，**无需改数据库 Schema 迁移**）：

1. **岩浪（独立馆，`id: "yanlang"`）** — 完整 8 色与 V 级对照已确认：
   - `粉`（`V0-V1`，名义 `0.5`）→ `绿`（`V1-V2`，`1.5`）→ `黄`（`V2-V3`，`2.5`）→ `橙`（`V3-V4`，`3.5`）→ `红`（`V4-V5`，`4.5`）→ `紫`（`V5-V6`，`5.5`）→ `蓝`（`V6-V7`，`6.5`）→ `黑`（`V7-V7+`，`7.5`）。
2. **Upper 攀岩（连锁门店模板，`id: "upper-template"`, `brand: "Upper"`）** — 完整 10 色已确认：
   - `白 → 粉 → 绿 → 黄 → 棕 → 红 → 紫 → 深绿 → 蓝 → 黑`（不预设全局 V 级，`nominalVMin` / `nominalVMax` 为 `null`）；
   - 实际使用时按具体常去分店各自独立建行、独立填写坐标与 `hardness_offset`（连锁不同分店难度差异可能很大，绝不强行共用同一校准值）。
3. **香蕉攀岩（连锁门店模板，`id: "banana-template"`, `brand: "香蕉攀岩"`）** — 完整 8 色与馆内自有数字分级（**非 V 级**）已确认：
   - `灰 (0)` → `粉 (1-2)` → `红 (3-4)` → `黄 (5-6)` → `绿 (7-8)` → `蓝 (9-10)` → `紫 (11-12)` → `黑 (13-20)`；
   - `gymGradeLabel` 存 `"0"`..`"13-20"`，`nominalVMin` / `nominalVMax` 保持 `null`（避免与 V 级混淆）；同样按具体去过的分店各自独立建行与校准 `hardness_offset`。

## 5. API 契约与幂等规则

| 端点 | 用途 | 关键行为与约束 |
| --- | --- | --- |
| `GET /api/health` | 健康检查 | 返回 `{ ok: true, db: "ready", migrationVersion }` |
| `GET /api/gyms` | 获取门店列表 | 返回全部门店（含解析后的 `gradeBands`、`hardnessOffset`、`coordinates`） |
| `POST /api/gyms` | 新建门店/分店 | Zod 校验后写入新门店（支持连锁品牌按模板克隆后改分店名、坐标与 `hardnessOffset`） |
| `PUT /api/gyms/:id` | 更新门店配置 | 支持随时更新色标、坐标或单独调整某分店 `hardnessOffset` |
| `POST /api/sync/session` | **幂等同步单场训练** | 接收 `{ session, problems, attempts }`，经 Zod 严格校验（枚举、`srpe` 1–10、`styles`/`techniques` 至多 2 项、外键引用合法）后，在**单个 `BEGIN IMMEDIATE ... COMMIT` 事务**内按客户端 UUID `id` 对 `sessions`、`boulder_problems`、`climb_attempts` 执行 Upsert。 |
| `GET /api/sessions` | 场次列表 | 按 `started_at` 倒序返回场次摘要（含馆名、时长、心率、sRPE、有效把数统计） |
| `GET /api/sessions/:id` | 场次详情 | 返回单场次完整字段及其关联线路与把数明细 |
| `GET /` | 本机最简数据核对页 | 服务端直接渲染干净 HTML，展示预置门店与色标状态、训练场次列表及单场线路/把数明细（零前端构建步骤） |

### `POST /api/sync/session` 幂等与更新规则
- **重复推送完全相同载荷**：SQLite 行数不增加，返回 HTTP `200` 与 `{ ok: true, sessionId, stats: { session: "updated" | "created", problemsCreated, problemsUpdated, attemptsCreated, attemptsUpdated } }`。
- **后续增量重推**：当 iPhone 补充了爬后 `sRPE`、用户在 Page 2 补充了风格/细分标签，或手表触发了顶部 1 键撤销（携带 `undoneAt`）后再次推送同一场次时，后端按 `id` 原地更新对应记录，不产生重复行。

## 6. 关键技术选型与待确认项

1. **运行时与包管理器**：`Node.js 24`（本机实测 `v24.22.1`）+ `npm`（本机实测 `11.19.1`），CI 使用 `ubuntu-latest` + Node 24。
2. **SQLite 驱动**：直接采用 Node.js 24 内置 **`node:sqlite`（`DatabaseSync`）**，无需在 Windows 与 Linux CI 编译 `better-sqlite3` C++ 原生模块（规避 `node-gyp` 环境坑）。
3. **AOCI 接入方式（已选定方案 A）**：采用官方 `aoci-spec/aoci-code` release 二进制：Windows 本机安装到仓库外工具目录（`D:\Pi\tools\aoci\aoci.exe`）完成初始化与索引维护，并在 `ubuntu-latest` CI 拉取同版本二进制执行校验。

## 7. 验收标准（AC）

- [x] **AC-1（Schema 与迁移可重复）**：空库启动自动执行迁移建出 4 张核心表并导入预置岩馆；重复启动幂等不报错；外键与枚举约束生效（非法 `wall_angle`、`srpe` 越界或超过 2 项标签均被拒绝）。（`tests/db-migrations.test.ts` 3/3 通过）
- [x] **AC-2（幂等同步无重复）**：Vitest 集成测试与本机模拟脚本连续两次向 `POST /api/sync/session` 推送同一场训练（含多条线路与把数），SQLite 行数不翻倍；第三次补推 `sRPE` 与 `undoneAt` 软撤回能原地更新且无重复行。（`tests/sync-and-api.test.ts` 与实时 `npm run sim:sync` 均验证通过）
- [x] **AC-3（分店独立性验证）**：同一连锁品牌创建两家分店（不同坐标与不同 `hardness_offset`），各自独立存取且互不影响。（`tests/sync-and-api.test.ts` 通过）
- [x] **AC-4（本机核对页可读）**：启动本机服务后浏览器访问 `GET /`，能清晰看到已确认的 3 家预置岩馆色标（岩浪 V0–V7+、Upper 10 色、香蕉 0–20 体系）、模拟场次（馆名/时长/心率/sRPE）及线路/把数明细。（`tests/sync-and-api.test.ts` 与实机 `GET /` HTTP 200 验证通过）
- [x] **AC-5（CI 与索引门禁全绿）**：本机 `npm run typecheck`（0 错误）、`npm test`（6/6 通过）、`aoci v0.1.1` 完成 38 条代码认知条目写入（`aoci verify --json` 与 `aoci check --json` 均返回 0 且 `governance_aligned: true`）；`.github/workflows/server-ci.yml` 覆盖 `ubuntu-latest` 门禁，`.github/workflows/build-unsigned-ipa.yml` 已加 `watch/**` 路径过滤。
