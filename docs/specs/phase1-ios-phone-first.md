# ClimbProbe / VLoad · iOS 手机端后端重写蓝图

**Phone-First Architecture Blueprint · v1.0**

| 项目 | 内容 |
|---|---|
| 设计基线 | `49ee0fb718a0a1c90c1ac5e38d973784d7bf4939` |
| 参考实现 | `codex/finish-sync` @ `dd84517` |
| 当前工作树 | `feat/ios-phone-first` |
| Step 2 | `gpt-6.2-sol (xhigh)`，数据层、业务逻辑、ViewModel、测试 |
| Step 3 | `gpt-6.3-astra (xhigh)`，仅 Figma 高保真预览 |
| 本轮性质 | 只读架构设计，未修改任何文件、未提交、未切换分支 |

---

## 设计结论

我建议把 iPhone 端直接升级为一座**拥有完整训练历史的本地数据库**，以系统原生 SQLite3 为底座，保留现有 Swift 数据模型和手表通信协议，将单场复盘、纠错、待续线管理、整库迁移全部建立在手机本地数据上。

Windows 继续提供现有 API、SQLite 存储和网页核对能力，但退出所有核心业务决策。

最终要达到的体验是：

> 晚上 10 点结束训练，电脑关机，手机没有网络。打开 ClimbProbe，刚刚的训练已经排在第一位。可以看到今晚爬了多少条线、用了多少把、哪些颜色卡住了、哪条老线终于拿下。顺手修正一次误触，填个 sRPE，把已经拆掉的紫线归档。下次再去这个馆，手表接力条就是最新的。

**这是本次架构的第一验收场景。**

---

# 〇、源码审阅与基线事实

已读取指定的 `watch/project.yml`、`watch/Shared/`、`watch/iOSApp/` 全部文件、`RecordingTests.swift`，以及参考分支指定的四份文件。

另外核对了 `WatchSessionStore.swift`、`ClimbDraft.swift`、`ClimbWorkoutManager.swift`、手表录入逻辑、Windows 服务端 Schema 与 Repository、现有 GitHub Actions。

当前环境未提供可调用的 AOCI 服务，工作树也没有 `.mcp.json`。本次严格遵守零写入要求，以固定 Git 对象中的源码为依据，没有建立正式 AOCI 认知收据。

## 0.1 现有架构中，值得保留的部分

| 现有实现 | 判断 |
|---|---|
| `SyncSessionPayload` | 已经很接近完整单场数据包，直接作为领域模型基础 |
| `SyncProblemInput`、`SyncAttemptInput` | 线路和尝试记录分离，支持跨场续磕，设计正确 |
| `SyncAttemptInput.effectiveAttemptCount` | 已有把数兼容逻辑，可以复用并补充精度信息 |
| `RelayLine` | 已具备线路快照、最近尝试时间、累计把数 |
| `WatchSyncProtocol` | 已有压缩、自定义馆传输、ACK、容量保护 |
| `SyncDisk` | 保留用于 Watch、旧数据迁移、文件交换 |
| `GymLocation`、`GymMatcher` | 已有定位权限、精度、时效、距离判断 |
| `DefaultGyms` | 18 家真实门店种子，8 色及 10 色体系齐备 |
| `ServerSyncClient` | HTTP 适配器基础完整，改造为可选备份客户端 |
| `RecordingTests.swift` | 直接编译生产代码的轻量测试方式，非常适合继续沿用 |

此次不需要推翻共享模型，也不需要重做手表录入系统。

## 0.2 现在真正限制手机端的六个问题

### 问题一：训练历史和上传队列共用了一个模型

`watch/iOSApp/iOSSyncCoordinator.swift:23` 中的 `PhoneSessionEntry.attemptCount` 实际计算的是有效记录条数。

而当前手机保存的 `PhoneSessionEntry` 同时承担了：

- 训练数据；
- 上传状态；
- 上传错误；
- 页面展示；
- 待续线计算输入。

一旦接入编辑、统计和恢复，这些职责会相互干扰。

特别是当前 `sync()` 在网络请求结束后会重新保存整份 `PhoneSessionEntry`。请求期间若用户修改了训练，迟到的旧对象就存在覆盖新数据的风险。

### 问题二：待续线部分依赖远端快照

`iOSSyncCoordinator.swift:351–370` 的核心逻辑是将 `remoteProjects` 与尚未同步的场次合并，再参考已同步场次消除旧状态。

当前实现已经支持一定程度的离线接力，但仍然把 Windows 返回的线路快照当作重要历史基础。

手机拥有完整训练历史后，应当直接从历史记录计算当前待续线。

### 问题三：现有服务端没有完整版本防护

基线 `server/src/db/repositories.ts:431` 直接使用传入的 `sync_version` 更新数据库。

这意味着旧版本重放仍可能覆盖高版本数据。

参考分支已经提供了有价值的防护思路，尤其是：

- 低版本拒绝；
- v2 起同版本只允许内容等价重试；
- 缺席字段与显式 `null` 分离；
- 禁止跨场抢占记录；
- 归档独立于场次重推。

这些规则值得吸收，但基线尚未具备对应的远端能力。

### 问题四：一条记录不等于一条线路，也不等于一把

这是整套复盘系统最重要的统计前提。

现有 `ClimbDraft.swift` 允许同一 `problemId` 在一场训练中存在多条有效记录。

例如：

| 时间 | 线路 | 本次把数 | 结果 |
|---|---|---:|---|
| 19:20 | 橙 A | 3 | 未完攀 |
| 19:42 | 橙 A | 2 | 续磕完攀 |

正确统计为：

- 1 条线路；
- 2 条有效记录；
- 5 把；
- 1 条多次完攀；
- 0 条当前未完攀。

所有总览、色带分布、时间轴和高光都必须遵循同一口径。

### 问题五：当前采集字段存在真实边界

从 `WatchSessionStore.swift:88–108` 和 `ClimbDraft.swift:109、176` 可以确定：

| 字段 | 真实采集情况 | 手机处理方式 |
|---|---|---|
| `durationSec` | 已扣除暂停时间 | 作为有效训练时长 |
| `startedAt/endedAt` | 训练起止时间 | 计算自然经过时间 |
| `warmupDurationSec` | 模型存在，当前未填写 | 显示未记录 |
| `avgHr/maxHr` | 有条件采集 | 可直接展示 |
| `activeKcal` | 有条件采集 | 可直接展示 |
| `hrZones` | 当前明确传 `nil` | 不生成虚构心率分区 |
| `recordedAt` | 一条记录的提交时间 | 用于时间轴 |
| `attemptCount` | 支持记录真实把数 | 优先使用 |
| `undoneAt` | 支持撤回 | 所有正式统计排除 |

还有一个容易忽略的细节。

手表结束训练时，`flushSavedCounters(at:)` 会将尚未结算的计数器统一写入结束时间。因此多条记录可能拥有完全相同的时间戳，不能据此推断用户在最后一秒连续爬了多条线。

### 问题六：当前没有可独立恢复的整库文件

原来的数据分散在多个目录和缓存文件里，用户很难确认自己是否已经完整备份。

对自签 IPA 用户而言，**整库导出、验证和恢复应与训练记录本身同等重要。**

---

# 一、架构总览与核心取舍

## 1.1 Phone-First 数据流

```mermaid
flowchart TB
    subgraph Watch["Apple Watch"]
        A["训练录入 / HealthKit"]
        B["草稿与待发送队列"]
        C["岩馆目录与接力条"]
        A --> B
    end

    subgraph Phone["iPhone · 本地权威数据源"]
        D["Watch Bridge"]
        E["接收校验与版本保护"]
        F[("SQLite Local Store")]
        G["Session Repository"]
        H["Analytics Engine"]
        I["Editing Service"]
        J["Relay Engine"]
        K["Gym Repository"]
        L["ViewModels"]
        M["JSON Export / Restore"]
        N["Backup Worker"]
        O["HealthKit Reader · 可选"]

        D --> E --> F
        F --> G --> H --> L
        L --> I --> F
        F --> J --> D
        F --> K --> D
        F <--> M
        F --> N
        O -.-> H
    end

    B -->|"已有 v1 场次包"| D
    D -->|"本地提交后 ACK"| B
    D -->|"岩馆 + 待续线快照"| C

    M <--> P["文件 App / 外部存储"]
    N -.->|"可关闭、可延迟"| Q["Windows Backup API"]
    Q --> R[("Windows SQLite")]
```

整个系统只有一个手机业务事实来源，即 `PhoneStore` 管理的 SQLite 数据库。

## 1.2 五条架构不变量

1. **本地事务提交成功，训练即保存成功。**
2. Watch ACK 仅表示手机已经可靠接管数据，与 Windows 无关。
3. 分析结果、接力条、列表摘要全部可从本地数据重新生成。
4. 网络回执只能更新备份状态，绝不回写训练正文。
5. 任何手动编辑、撤回、归档，重启后都必须保持一致。

## 1.3 S1–S7 最终分级

| 能力 | 分级 | 本次范围 | 取舍理由 |
|---|---|---|---|
| **S1 单场总览** | **Core** | 总览指标、色标、时长、心率、热量、sRPE | 数据齐全，直接决定打开手机的第一印象 |
| **S2 色带战绩** | **Core** | 真实色序、完攀分类、平均把数、最高色带 | 抱石专属信息密度最高的模块之一 |
| **S3 时间轴** | **Core** | 有效事件、撤回记录、间隔、高光标记 | 现有时间戳足够支撑逐条复盘 |
| S3 节奏洞察 | Stretch | 前后半场效率、长间隔统计 | 记录粒度会影响解释，需要谨慎定义 |
| **S4 心率摘要** | **Core** | 均值、峰值、热量、已有分区 | 直接使用手表汇总 |
| S4 心率曲线 | Stretch | iPhone HealthKit 实际样本与事件叠加 | 受授权、样本同步和签名环境影响 |
| **S5 技术与地形** | **Core** | 三个维度分别统计分布、完攀率 | 数据已存在，纯 Swift 计算成本较低 |
| S5 三维交叉分析 | Deferred | 任意地形、风格和技术组合矩阵 | 单场样本稀疏，容易制造假洞察 |
| **S6 交互复盘与纠错** | **Core** | 场次编辑、逐条纠错、撤回恢复、归档 | 手机取得数据主权的关键 |
| **S7 高光摘要** | **Core** | 确定性生成结构化高光和摘要句 | 复用前述指标，成本低且产品价值高 |
| S7 分享卡 | Deferred | 海报、图片导出与分享 | 留到视觉语言确定之后 |

**本次核心覆盖全部七项中的高价值部分。**

优先实现采集数据能够可靠支撑的内容。热身、真实休息时间、心率逐点波形等缺少证据的部分保持明确的缺失状态。

## 1.4 明确不进入本次实现

- ACWR、全身训练负荷与局部机械负荷；
- 多月趋势和跨馆统一难度；
- 伤病档案及医学判断；
- 长期 Project 生命周期和媒体资产；
- 睡眠、HRV、静息心率；
- 云账号、CloudKit、多用户、跨设备协同编辑；
- 大规模 SwiftUI 视觉重写。

保留稳定的 UUID、时间、标签和原始数据即可，无须为未来功能预建大量空表。

---

# 二、本地存储与数据模型设计

## 2.1 存储选型

### 推荐：系统 SQLite3 + Swift 强类型模型 + 单一 Store Actor

| 方案 | 优点 | 本项目的不足 |
|---|---|---|
| 继续 JSON 文件库 | 迁移简单，便于目视检查 | 跨文件事务、分页、索引、恢复和版本控制逐渐复杂 |
| SwiftData | 声明式模型，开发便捷 | 需要调整 iOS 16 基线 |
| Core Data | 系统成熟方案 | 对当前数据交换和迁移目标而言模型维护成本较高 |
| GRDB | SQLite 封装优秀 | 增加第三方依赖及工程接入 |
| **原生 SQLite3** | **系统自带、事务可靠、索引明确、易于迁移** | 需要自行维护精简的安全封装 |

本项目规模适合直接使用 `import SQLite3`。

不升级最低系统版本，不引入 ORM，不建立第二套独立模型体系。

数据库路径建议为：

```text
Application Support/
└── VLoadiOS/
    ├── Store/
    │   └── vload.sqlite
    ├── session-queue/            旧文件，迁移后保留
    ├── pending-gyms/             旧文件，迁移后保留
    ├── gyms-cache.json
    ├── custom-gyms-catalog.json
    ├── projects.json
    └── MigrationReports/
```

数据库连接初始化：

```sql
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA synchronous = FULL;
PRAGMA busy_timeout = 3000;
```

所有写操作通过一个 `actor PhoneStore` 串行进入。

事务内只执行同步数据库操作，不允许网络请求、HealthKit 查询或者其他跨 Actor 的 `await`。外键启用在事务开始前完成，符合 [SQLite PRAGMA 文档](https://sqlite.org/pragma.html) 和 [事务语义](https://www.sqlite.org/lang_transaction.html)。

## 2.2 数据模型采用「单场完整快照 + 可重建索引」

这是我建议本次采用的关键设计。

现有 `SyncSessionPayload` 已经完整表达一次训练。手机保留这份数据结构，避免将每个可选字段重新拆成两套需要长期同步维护的模型。

同时通过 SQLite 建立列表索引、线路引用关系、归档和备份状态。

```text
SessionDocument
 ├── SyncSessionPayload           当前有效训练正文
 │    ├── SyncSessionInput
 │    ├── [SyncProblemInput]
 │    └── [SyncAttemptInput]
 ├── GymSnapshot                  历史色标与馆名
 ├── OriginalWatchPayload         原始采集证据
 └── LocalMetadata                本地修改与来源信息
```

### 为什么保留完整单场快照

假设用户上周爬了一条红线，当时是小仰角，本周续磕时补充了技术标签。

历史详情仍然应该展示对应场次保存时的信息。将所有历史记录强制关联到一份不断变化的全局 `Problem`，容易让后续编辑悄悄改变过去的复盘结果。

单场快照可以自然解决这类问题，也让整场编辑、导出、恢复和 Windows 上传拥有相同的数据边界。

## 2.3 核心表结构

以下是 Step 2 的 Schema v1 实施契约。

### `sessions` — 场次主表

| 字段 | 类型 | 用途 |
|---|---|---|
| `id` | TEXT PK | 原始场次 UUID |
| `gym_id` | TEXT | 当前绑定岩馆 |
| `started_ms` | INTEGER | UTC 毫秒时间，用于排序 |
| `ended_ms` | INTEGER NULL | 结束时间 |
| `duration_sec` | INTEGER NULL | 有效训练时长 |
| `srpe` | INTEGER NULL | 1–10 |
| `has_notes` | INTEGER | 备注是否存在 |
| `payload_json` | BLOB | 当前 `SyncSessionPayload` |
| `original_watch_json` | BLOB NULL | 首次接收的原始手表包 |
| `gym_snapshot_json` | BLOB | 当次使用的岩馆及色带 |
| `sync_version` | INTEGER | 对外数据版本 |
| `local_revision` | INTEGER | 本地乐观锁版本 |
| `watch_version` | INTEGER NULL | 已接管的手表源版本 |
| `payload_digest` | TEXT | 当前正文摘要 |
| `watch_digest` | TEXT NULL | 原始手表正文摘要 |
| `created_ms` | INTEGER | 首次入库 |
| `modified_ms` | INTEGER | 最近有效修改 |
| `origin` | TEXT | watch / legacy / import |

索引：

```sql
CREATE INDEX idx_sessions_time
ON sessions(started_ms DESC, id DESC);

CREATE INDEX idx_sessions_gym_time
ON sessions(gym_id, started_ms DESC, id DESC);

CREATE INDEX idx_sessions_missing_srpe
ON sessions(started_ms DESC, id DESC)
WHERE srpe IS NULL;
```

列表分页使用 `(started_ms, id)` 游标，避免大数据量下的 `OFFSET` 翻页问题。

`srpe`、时间等列是服务查询的投影，必须与 `payload_json` 在同一事务内更新。

### `session_summaries` — 可重建列表摘要

| 字段 | 用途 |
|---|---|
| `session_id` PK/FK | 对应场次 |
| `source_revision` | 生成该摘要时的本地版本 |
| `analytics_version` | 统计规则版本 |
| `summary_json` | `SessionOverview` 的编码结果 |

这里可以缓存最常用的完攀数、总把数、最高色带等信息。

详情页仍从原始场次即时计算。统计规则改变时只需重新生成摘要，不迁移历史正文。

### `problem_refs` — 跨场线路引用索引

```text
PRIMARY KEY(session_id, problem_id)

session_id
problem_id
gym_id
first_seen_ms
last_active_ms
```

另建 `(problem_id, last_active_ms DESC)` 索引。

用途包括定位某条线路涉及哪些场次、检查跨馆错误、重算接力条。

### `attempt_refs` — 尝试记录索引

```text
attempt_id       TEXT PRIMARY KEY
session_id       TEXT
problem_id       TEXT
recorded_ms      INTEGER
ordinal          INTEGER
is_undone        INTEGER
```

`attempt_id` 全局唯一，禁止通过导入或者手表补传将已有记录转移到另一场训练。

`ordinal` 保存原始数组顺序，解决统一结算导致的同时间戳排序问题。

### `gyms` — 手机本地岩馆目录

```text
id                 TEXT PRIMARY KEY
record_json        BLOB
origin             TEXT
local_revision     INTEGER
modified_ms        INTEGER
is_archived        INTEGER
```

使用原有 `GymRecord`，保留 WGS-84 坐标、半径、色标、品牌、门店、备注等字段。

采用软停用机制。已经关联训练的岩馆不能物理删除。

首轮支持：

- 新增岩馆；
- 改名与备注；
- 坐标校准；
- 调整围栏半径；
- 修改色标定义；
- 停用与重新启用；
- 手表目录回推。

历史训练保留原始色标快照。

### `problem_archives` — 用户手动归档

```text
problem_id         TEXT PRIMARY KEY
gym_id             TEXT
archived_ms        INTEGER
local_revision     INTEGER
reason             TEXT NULL
```

归档与 `undoneAt` 分离。

一条真实爬过的线路即使已经拆掉，仍然属于过去的训练历史。

### `relay_seeds` — 旧待续线路兼容数据

```text
problem_id         TEXT PRIMARY KEY
line_json          BLOB
through_ms         INTEGER
prior_attempts     INTEGER
origin             TEXT
```

仅用于迁移旧 `projects.json` 中手机缺少完整历史明细的线路。

新产生的本地待续线无需写入此表。

### `backup_jobs` — Windows 备份任务

```text
kind               TEXT
entity_id          TEXT
target_id          TEXT
wanted_revision    INTEGER
wanted_version     INTEGER
wanted_digest      TEXT
acked_revision     INTEGER NULL
acked_digest       TEXT NULL
state              TEXT
retry_count        INTEGER
next_retry_ms      INTEGER NULL
last_error         TEXT NULL
last_success_ms    INTEGER NULL
lease_id           TEXT NULL

PRIMARY KEY(kind, entity_id, target_id)
```

`kind` 支持：

```swift
enum BackupKind: String, Codable {
    case gym
    case session
    case archive
}
```

同一对象连续修改十次，只保留最新待备份目标。

### 其他必要管理表

| 表名 | 职责 |
|---|---|
| `watch_receipts` | 已可靠接管的场次、新馆 ID 与接收顺序 |
| `migration_log` | 旧文件指纹、导入结果、失败原因 |
| `conflicts` | 同 ID 异内容包、无法自动解决的导入冲突 |
| `store_meta` | 安装身份、导出记录、数据修订序号 |

不需要额外建立训练负荷表、每日统计表、心率样本表、用户画像表。

## 2.4 四种版本必须彻底区分

| 版本 | 管理对象 | 何时变化 |
|---|---|---|
| `PRAGMA user_version` | SQLite Schema | 数据库结构迁移 |
| `exportSchemaVersion` | JSON 整库契约 | 文件格式变化 |
| `syncVersion` | 场次对外传输内容 | 每次有效训练正文修改 |
| `localRevision` | 手机本地编辑并发 | 本地正文提交 |

额外使用 `analyticsVersion` 管理可重建缓存。

不允许用同步成功时间、文件修改时间或者服务器更新时间替代上述版本。

## 2.5 旧 `VLoadiOS/` 无损迁移

### 旧文件映射

| 真实旧路径 | 迁移目标 |
|---|---|
| `session-queue/*.json` | `sessions`、相关索引及旧备份状态 |
| `pending-gyms/*.json` | `gyms` + 对应备份意图 |
| `gyms-cache.json` | 岩馆目录 |
| `custom-gyms-catalog.json` | 保留自定义岩馆 |
| `projects.json` | `relay_seeds` |
| `archives.json` | 兼容参考分支已使用的数据 |
| `UserDefaults.VLoadServerAddress` | 保留地址配置，不自动启用备份 |

迁移需要独立的兼容解码模型：

```swift
struct LegacyPhoneSessionEntry: Decodable {
    let payload: SyncSessionPayload
    let status: LegacyStatus
    let error: String?
    let climbsUploaded: Bool?
}

struct LegacyPendingGym: Decodable {
    let gym: GymRecord
    let operation: Operation
}
```

兼容 `queued`、`synced`、`failed`，以及 `create`、`calibrate`、`createThenCalibrate`。

### 迁移流程

1. 创建新库和表，验证当前 Schema。
2. 扫描旧文件，记录源文件指纹。
3. 初始化 `DefaultGyms.all`。
4. 依次合并自定义馆目录、旧缓存、待上传馆定义。
5. 解码每个旧场次，校验 UUID、引用关系、字段和把数。
6. 对同 ID 完全相同的内容去重。
7. 对同 ID 异内容的数据生成冲突记录，保留原始字节。
8. 导入旧待续线及归档状态。
9. 重建索引、列表摘要、接力条。
10. 输出迁移报告，通过数据库完整性及外键检查。
11. 提交迁移完成标记，切换到数据库读写。

**迁移成功也不主动删除旧文件。**

旧文件以后只作为恢复证据。新版本正常启动不再将它们重新覆盖到现役数据库。

单个文件损坏时，保留原文件、记录原因，继续导入其他有效数据。数据库打开失败或迁移整体失败时，进入明确的恢复状态，禁止静默创建一座空白新库并回推空接力条。

建议输出：

```text
旧数据迁移完成

场次                     46
有效记录                 612
已撤回记录                19
岩馆                      21
待续线路                  13
需要核对                   1

原始文件已保留
```

### 旧待续线的去重规则

旧 `projects.json` 已经含有累计把数，直接与所有历史训练求和会产生重复。

针对每条旧线路：

- 有完整本地历史时，以本地记录重新推导。
- 仅有远端历史时，保留原始 `RelayLine`。
- 历史不完整时，以旧快照的 `lastAttempt` 为边界，保留快照之前无法被本地记录解释的累计把数。
- 后续新增有效记录只累加一次。
- 若已有更晚的完攀记录或归档，旧快照不能复活线路。

可以在迁移时一次性计算：

```text
历史缺口把数 =
    max(0, 旧快照累计把数 - 快照时间内已知本地把数)
```

持久化该缺口及边界，日常重算时使用缺口加本地有效把数。后续导入更早历史时重新核对缺口，存在歧义则提示核对。

## 2.6 整库 JSON 导出与恢复

### 文件格式

建议文件名：

```text
VLoad-Backup-20261219-223015.json
```

逻辑结构：

```json
{
  "format": "com.ming9od.vload.backup",
  "schemaVersion": 1,
  "exportId": "UUID",
  "exportedAt": "2026-12-19T14:30:15.000Z",
  "appVersion": "0.1.0",
  "counts": {
    "sessions": 46,
    "gyms": 21,
    "attempts": 631,
    "archives": 8,
    "relaySeeds": 3
  },
  "body": {
    "gyms": [],
    "sessions": [],
    "archives": [],
    "relaySeeds": [],
    "conflicts": []
  },
  "bodySHA256": "..."
}
```

每份 Session 包含当前正文、岩馆色标快照、原始手表包和必要的版本信息。

### 必须导出

- 全部场次，包括已备份和未备份；
- 全部尝试，包括 `undoneAt`；
- 全部本地岩馆，包括停用的馆；
- 历史岩馆快照；
- 手动归档；
- 未被本地完整历史覆盖的待续线；
- 待核对的原始数据；
- 必要来源信息及版本。

### 不导出

- Windows 地址和连接配置；
- 临时网络错误和正在执行的请求；
- 可重建列表缓存；
- Watch ACK 队列；
- 即时定位历史；
- 单独查询的 HealthKit 心率原始样本。

### 文件校验

使用系统 `CryptoKit` 对规范化 `body` 计算 SHA-256，导出和导入必须共用同一编码实现。

固定对象键排序、日期编码、数组顺序和数字表示，避免导入时因序列化顺序变化产生误报。增加跨版本固定样本测试。

摘要用于检测意外损坏，不提供防篡改认证，也不代表文件已经加密。

### 恢复策略

提供两个入口。

**模式 A：合并恢复，默认推荐**

| 情况 | 处理 |
|---|---|
| 本地不存在该 ID | 直接导入 |
| ID、内容均相同 | 跳过 |
| 本地为原始 Watch v1，备份为可验证的同源编辑版 | 导入编辑版 |
| 本地已有更高版本且来源一致 | 保留本地 |
| 同 ID、同版本、异内容 | 标记冲突 |
| 同 ID、来源不明或历史分叉 | 标记冲突，不静默覆盖 |

不同安装实例的 `localRevision` 不能直接比较大小。

**模式 B：完整替换恢复**

适合重装后的空库，或者明确希望恢复整个旧数据库的情况。

执行顺序：

1. 读取并校验文件；
2. 检查 Schema 支持范围；
3. 预览导入数量、冲突及将替换的数据；
4. 非空库替换前先生成当前库的恢复副本；
5. 在隔离数据库中建立候选库；
6. 验证外键、计数、摘要和接力条；
7. 关闭现役连接，安全切换数据库；
8. 重新打开并检查，失败恢复原库；
9. 确认成功后重新发送 Watch 快照。

不允许直接覆盖正在打开的 SQLite 文件，也不能只复制主数据库并忽略 WAL。

### 自签用户最重要的产品细节

备份应当允许使用系统文件选择器，将文件保存到应用容器外，例如 iCloud Drive、外部存储或者用户选择的可持久化目录。

完整备份的成功条件包括：

- 文件写入完成；
- 从目标位置重新读取；
- 摘要正确；
- 导出数量正确；
- 能够通过恢复预检。

**仅在 App 自身的 Application Support 里保存备份，不能满足卸载恢复需求。**

建议记录最近一次已验证导出时间及之后新增的训练数量。

---

# 三、模块划分与 Swift 接口契约

## 3.1 分层原则

```text
SwiftUI
   ↓
@MainActor ViewModels
   ↓
Application Services
   ↓
Repositories / Pure Engines
   ↓
PhoneStore Actor
   ↓
SQLite3
```

外部设备通过独立适配器接入。

```text
WatchConnectivity ── WatchRelayBridge
URLSession ───────── WindowsBackupAdapter
HealthKit ────────── HeartRateProvider
FileDocument ─────── LibraryTransferService
```

禁止将数据库、网络和统计逻辑重新塞回 `ContentView` 或单一 Coordinator。

## 3.2 领域对象

以下为接口设计示意，供下一棒直接实现。

```swift
struct SessionDocument: Codable, Equatable {
    let payload: SyncSessionPayload
    let gymSnapshot: GymRecord
    let originalWatchPayload: SyncSessionPayload?
    let localRevision: Int64
    let watchVersion: Int?
    let modifiedAt: Date
    let origin: SessionOrigin

    var id: String { payload.session.id }
}

struct SessionCursor: Codable, Equatable {
    let startedAtMS: Int64
    let id: String
}

struct SessionQuery {
    var gymID: String?
    var missingSRPEOnly: Bool
    var missingNotesOnly: Bool
    var limit: Int
    var cursor: SessionCursor?
}

struct SessionPage {
    let items: [SessionListItem]
    let nextCursor: SessionCursor?
}

enum BackupState: Equatable {
    case disabled
    case pending
    case uploading
    case confirmed(Date)
    case failed(String)
    case conflict(String)
    case unsupported
}
```

`SessionListItem` 是列表专用读取模型，不将完整 `payload` 随列表反复解码和传递。

```swift
struct SessionListItem: Identifiable {
    let id: String
    let gymID: String
    let gymName: String
    let startedAt: Date
    let durationSec: Int?
    let sentCount: Int
    let unfinishedCount: Int
    let flashCount: Int
    let tries: TryTotal
    let highestSentBand: GradeBand?
    let srpe: Int?
    let hasNotes: Bool
    let backup: BackupState
}
```

## 3.3 Store 与 Repository

```swift
protocol SessionRepository {
    func list(_ query: SessionQuery) async throws -> SessionPage

    func session(id: String) async throws -> SessionDocument

    func sessions(
        referencing problemID: String
    ) async throws -> [SessionDocument]
}

protocol GymRepository {
    func gyms(
        includeArchived: Bool
    ) async throws -> [GymRecord]

    func gym(id: String) async throws -> GymRecord?

    func save(
        _ gym: GymRecord,
        expectedRevision: Int64?
    ) async throws

    func setArchived(
        gymID: String,
        archived: Bool
    ) async throws
}

protocol WatchIngesting {
    func ingest(
        _ incoming: IncomingWatchSession
    ) async throws -> IngestResult

    func ingestGym(
        _ gym: GymRecord
    ) async throws -> IngestResult
}
```

由同一个 `PhoneStore` Actor 实现事务相关协议，保证多个实体可以在同一次事务里更新。

```swift
actor PhoneStore:
    SessionRepository,
    GymRepository,
    WatchIngesting,
    SessionEditing,
    BackupQueue
{
    private let database: SQLiteDatabase
}
```

建议提供明确的初始化依赖：

```swift
init(
    databaseURL: URL,
    clock: @escaping () -> Date,
    seedGyms: [GymRecord]
) throws
```

这样测试可以直接使用临时数据库和固定时间。

## 3.4 编辑服务

```swift
enum FieldChange<Value> {
    case unchanged
    case set(Value)
    case clear
}

struct SessionPatch {
    var srpe: FieldChange<Int> = .unchanged
    var notes: FieldChange<String> = .unchanged
    var gym: GymReassignment?
}

struct AttemptPatch {
    var gradeCode: String?
    var wallAngle: WallAngle?
    var attemptCount: Int?
    var result: AttemptResult?
    var styles: [ClimbStyle]?
    var techniques: [ClimbTechnique]?
}

struct GymReassignment {
    let targetGymID: String
    let gradeMapping: [String: String]
}

protocol SessionEditing {
    func editSession(
        id: String,
        expectedRevision: Int64,
        patch: SessionPatch
    ) async throws -> SessionDocument

    func editAttempt(
        sessionID: String,
        attemptID: String,
        expectedRevision: Int64,
        patch: AttemptPatch
    ) async throws -> SessionDocument

    func setUndone(
        sessionID: String,
        attemptID: String,
        undone: Bool,
        expectedRevision: Int64
    ) async throws -> SessionDocument

    func archiveProblem(
        id: String,
        expectedLastAttempt: Date
    ) async throws

    func restoreProblem(
        id: String
    ) async throws
}
```

这里最重要的设计是 `FieldChange`。

- `.unchanged` 表示用户根本没编辑；
- `.set` 表示赋值；
- `.clear` 表示用户主动清除。

后续同步不能把三者混为一谈。

## 3.5 Analytics Engine

统计引擎使用纯 Swift 值类型，不访问数据库、网络、HealthKit 或 SwiftUI。

```swift
protocol SessionAnalyzing {
    func analyze(
        _ session: SessionDocument,
        archivedProblemIDs: Set<String>
    ) throws -> SessionAnalysis
}

struct SessionAnalysis {
    let overview: SessionOverview
    let gradeBands: [GradeBandStats]
    let timeline: [TimelineEvent]
    let profile: SessionProfile
    let highlights: [SessionHighlight]
    let issues: [DataQualityIssue]
}

struct SessionOverview: Codable, Equatable {
    let elapsedSec: Int?
    let activeSec: Int?
    let warmupSec: Int?
    let mainTrainingSec: Int?

    let activeRecordCount: Int
    let distinctProblemCount: Int
    let sentCount: Int
    let flashCount: Int
    let continuationSentCount: Int
    let unfinishedCount: Int

    let totalTries: TryTotal
    let highestSentBand: GradeBand?

    let avgHr: Double?
    let maxHr: Double?
    let activeKcal: Double?
    let srpe: Int?
}

struct TryTotal: Codable, Equatable {
    let knownCount: Int
    let lowerBoundRecords: Int
    let unknownRecords: Int
}
```

一旦数据不完整，应由数据模型表达精度问题，避免到页面层才临时猜测。

## 3.6 Relay Engine

```swift
protocol RelayComputing {
    func compute(
        sessions: [SessionDocument],
        seeds: [RelaySeed],
        archivedProblemIDs: Set<String>
    ) -> [RelayLine]
}

protocol WatchRelayBridging {
    func publish(
        _ snapshot: PhoneWatchSnapshot
    ) async throws

    func refreshConnectionState() async

    func retryPendingPublication() async
}

struct PhoneWatchSnapshot {
    let revision: Int64
    let gyms: [GymRecord]
    let projects: [RelayLine]
    let acknowledgedSessionIDs: [String]
    let acknowledgedGymIDs: [String]
}
```

手机端建立自己的完整历史重算逻辑。

共享的 `RelayLine.merging` 继续服务手表草稿、未确认队列和已有的兼容逻辑。不要直接拿现有增量合并算法承担手机历史重建的全部职责。

## 3.7 Windows Backup Adapter

```swift
struct BackupTicket {
    let kind: BackupKind
    let entityID: String
    let targetID: String
    let revision: Int64
    let version: Int
    let digest: String
    let leaseID: UUID
}

struct BackupRequest {
    let ticket: BackupTicket
    let body: Data
}

protocol BackupQueue {
    func claimNext(
        now: Date
    ) async throws -> BackupRequest?

    func acknowledge(
        _ ticket: BackupTicket,
        at date: Date
    ) async throws

    func fail(
        _ ticket: BackupTicket,
        reason: BackupFailure
    ) async throws
}

protocol WindowsBackupAdapting {
    func checkConnection() async throws

    func upload(
        _ request: BackupRequest
    ) async throws -> BackupReceipt

    func capabilities() async throws -> BackupCapabilities
}
```

`BackupWorker` 只处理任务生命周期。

`ServerSyncClient` 负责 HTTP 编解码和现有 API 的具体调用。

## 3.8 整库交换和 HealthKit

```swift
protocol LibraryTransferring {
    func exportLibrary() async throws -> LibraryExport

    func inspectImport(
        _ data: Data
    ) async throws -> ImportPreview

    func restore(
        _ data: Data,
        mode: ImportMode,
        expectedStoreRevision: Int64
    ) async throws -> ImportReport
}

enum ImportMode {
    case merge
    case replace
}

protocol HeartRateProviding {
    func samples(
        from start: Date,
        to end: Date
    ) async throws -> [HeartRatePoint]
}

struct HeartRatePoint: Equatable {
    let timestamp: Date
    let bpm: Double
}
```

`HeartRateProviding` 属于 Stretch，先提供协议和可测试的空实现，核心复盘不能等待它。

## 3.9 ViewModel 组织方式

| ViewModel | 职责 |
|---|---|
| `LibraryViewModel` | 分页、按馆筛选、待补录筛选、列表刷新 |
| `SessionDetailViewModel` | 单场分析、时间轴、心率读取、局部刷新 |
| `PostClimbViewModel` | sRPE、备注、改馆 |
| `AttemptEditorViewModel` | 逐条纠错、软删和恢复 |
| `RelayViewModel` | 当前待续线、归档和恢复 |
| `GymDirectoryViewModel` | 新增、编辑、校准、停用和定位 |
| `BackupSettingsViewModel` | Windows 开关、备份进度、整库导出恢复 |

统一使用：

```swift
@MainActor
final class SessionDetailViewModel: ObservableObject {
    @Published private(set) var state: DetailState = .loading
}
```

修改成功后通过单一 `StoreChange` 事件源通知相关页面刷新。

建议使用 `AsyncStream<StoreChange>`，无需引入第三方状态管理框架。

---

# 四、统计口径、状态机与一致性边界

## 4.1 单场统一计算规则

### 有效数据集合

```swift
let active = payload.attempts.filter {
    $0.undoneAt == nil
}
```

工作流：

```text
全部记录
  → 排除已撤回
  → 按 problemId 分组
  → 组内按 recordedAt、原始 ordinal 排序
  → 计算每条线路本场结果
  → 汇总总览、分布、技术与高光
```

时间轴保留全部记录供用户审计，默认折叠已撤回记录。

### 线路结果

每条线路的本场结果使用最后一条有效记录的 `result`。

`SyncProblemInput.status` 必须由修改后的有效记录同步重建，不能仅修改 Attempt 而留下矛盾的 Problem 状态。

### 推荐统计公式

| 指标 | 计算方式 |
|---|---|
| 有效记录 | `undoneAt == nil` 的记录数 |
| 尝试线路 | 有效 `problemId` 去重数 |
| 完攀线路 | 本场最后有效结果为 `.sent` 的线路数 |
| 未完攀线路 | 本场最后有效结果为 `.unfinished` 的线路数 |
| Flash | 新线、仅一次有效尝试、精确 1 把、结果完攀、非续磕 |
| 多次完攀 | 所有非 Flash 的完攀线路 |
| 续磕通关 | 最终完攀记录 `isContinuation == true` 的线路 |
| 有效把数 | 全部有效记录的本次把数之和 |
| 最高完攀色带 | 已完攀线路中 `GradeBand.sortOrder` 最大值 |
| 本场完攀率 | 完攀线路数 ÷ 尝试线路数 |

Flash、多次完攀、未完攀构成互斥分类。

续磕通关是完攀线路上的附加属性，不再添加到完攀总数中。

### 区分同场续磕和跨场续磕

`isContinuation` 在当前手表实现中也可能表示本场再次尝试同一条线路。

因此建议区分：

```swift
enum ContinuationKind {
    case none
    case sameSession
    case previousSession
    case unknown
}
```

通过本场较早有效记录和历史 `problem_refs` 判断。

缺少历史来源时，只展示「续磕」，避免误写为「跨场通关」。

### 把数精度

| 输入 | 展示 | 统计 |
|---|---|---|
| `attemptCount = 9` | 9 把 | 精确计 9 |
| `.three` 且无 count | 3 把 | 精确计 3 |
| `.gt7` 且无 count | ≥8 把 | 下界计 8 |
| `.project` 且无 count | 把数未知 | 不增加已知把数，增加未知计数 |
| `.flash` + `isContinuation` | 1 把续磕 | 计 1，不算 Flash |

当前 `effectiveAttemptCount` 已经提供数值回退，但统计层必须额外保留「精确、至少、未知」的信息。

如果一场有 25 把已知记录及一条未知记录，页面应展示「已知 25 把 · 1 条未计数」。

不能展示成精确的 25 把。

### 时长

```text
自然经过时间 = endedAt - startedAt
有效训练时间 = durationSec
暂停时长 = 自然经过时间 - 有效训练时间
正式段时长 = durationSec - warmupDurationSec
```

最后一项只有两个字段都有效、且热身时长合理时才成立。

当前无法仅凭第一条爬墙记录的时间确定热身结束时刻。

有效训练时间也可能包含坐着休息和观察线路的时间，因此页面使用「有效训练」或「正式训练段」，避免将其描述为精确的手脚在墙时间。

## 4.2 S2 色带战绩

```swift
struct GradeBandStats: Identifiable {
    let band: GradeBand

    let flashCount: Int
    let otherSentCount: Int
    let continuationSentCount: Int
    let unfinishedCount: Int

    let tries: TryTotal
    let averageTriesPerProblem: Double?
    let averageTriesPerSend: Double?

    var id: String { band.id }
}
```

关键规则：

1. 使用场次的 `gymSnapshot.sortedGradeBands`。
2. 支持 8 色、10 色和自定义色标。
3. 使用真实的 `colorHex`、`textColorHex` 和 `label`。
4. 未尝试色带仍保留行，方便阅读难度边界。
5. 缺少对应色带时进入「未知色标」分组。
6. 平均把数按线路计算，同一条线多次记录先合并。
7. 存在未知把数时显示精度提示，避免制造精确均值。

禁止硬编码难度色序，也禁止根据颜色名称推测 V 级。

## 4.3 S3 时间轴

```swift
struct TimelineEvent: Identifiable {
    let id: String
    let problemID: String
    let timestamp: Date
    let offsetSec: Int
    let gapSincePreviousSec: Int?
    let band: GradeBand?
    let angle: WallAngle
    let result: AttemptResult
    let attempts: TryTotal
    let continuation: ContinuationKind
    let isUndone: Bool
    let badges: [EventBadge]
}
```

核心徽章：

| 徽章 | 条件 |
|---|---|
| Flash | 满足统一 Flash 规则 |
| 续磕 | `isContinuation` |
| 老线通关 | 可证明来自更早训练且本次完攀 |
| 死磕 | 本场该线累计至少 7 把 |
| 本场最高 | 完攀色带达到本场最高 `sortOrder` |
| 长间隔 | 距上一有效事件至少 15 分钟 |

7 把和 15 分钟是首轮可调整的产品阈值，无需引入用户偏好设置。

时间轴默认按自然时间展示，撤回记录不参与正式间隔计算。

如果多个结束时写入的事件共享 `endedAt`，可以显示「结束时集中记录」提示。现有载荷没有专门的结算来源字段，因此不应断言某一条一定来自自动结算。

### Stretch：前后半场效率

按起止自然时间中点分段，使用各段实际提交的把数和完攀事件。

```text
每 10 把完攀数 = 10 × 该段完攀事件数 / 该段已知把数
```

当把数不完整或某半场样本过少时，不生成比较结论。

这仅描述本场节奏，不能直接推断生理疲劳或训练质量。

## 4.4 S4 心率波形

Core 直接使用：

```swift
avgHr
maxHr
activeKcal
hrZones
```

Stretch 增加按需读取 HealthKit 心率样本。

- 打开详情后异步查询 `[startedAt, endedAt]`；
- 使用实际时间戳对齐事件；
- 去重、排序；
- 高密度样本可按时间窗口降采样；
- 样本明显中断时保留曲线断点；
- 无样本时只显示原始汇总；
- 不使用均值和峰值合成波形；
- 不将原始曲线写入 Windows 备份。

```swift
enum HeartRateSeriesState {
    case notRequested
    case loading
    case available([HeartRatePoint])
    case noSamples
    case unavailable
    case failed(String)
}
```

Apple 对 HealthKit 读取权限设置了隐私保护，应用无法可靠区分用户拒绝读取和没有可读样本。因此不要根据空查询结果显示「你拒绝了权限」。参见 [Apple HealthKit 授权说明](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)。

## 4.5 S5 技术与地形

使用已有枚举：

- `WallAngle`：Slab、直壁、小仰角、大仰角、屋檐；
- `ClimbStyle`：协调、平衡、力量、技巧、耐力；
- `ClimbTechnique`：Crimp、Sloper、Pinch、肩背、张力。

以去重后的本场线路为统计单位。

```swift
struct ProfileBucket: Identifiable {
    let id: String
    let label: String
    let attemptedProblems: Int
    let sentProblems: Int
    let totalTries: TryTotal
    let sendRate: Double?
}
```

同一线路可携带两个风格和两个技术标签，因此多选维度的计数总和允许超过线路数量。

未标注的线路单独显示，不能当作没有该技术。

旧版临时录入可能默认填入 `vertical`，历史数据应允许显示「旧版默认录入」质量提示，避免对旧记录做过度解读。

## 4.6 S7 高光引擎

推荐确定性生成结构化高光。

```swift
enum HighlightKind: String, Codable {
    case highestSend
    case continuationSend
    case flashSummary
    case persistence
    case sessionSummary
}

struct SessionHighlight: Identifiable, Codable {
    let id: String
    let kind: HighlightKind
    let problemID: String?
    let gradeCode: String?
    let value: Int?
    let priority: Int
}
```

推荐优先级：

1. 跨场续磕通关；
2. 本场最高完攀；
3. 多条 Flash；
4. 高把数未完攀；
5. 常规训练摘要。

高光句示例：

> 上次没过的红线，今晚回来第一把就拿下了。

> 9 条线路，7 条完攀，3 条 Flash。

> 紫线累计尝试 9 把，留到下次继续。

使用结构化数据选择句式，最多输出三条，避免重复讲述同一件事。

不接入大模型，不生成未经历史数据验证的「个人最佳」「突破瓶颈」等结论。

---

## 4.7 Watch 接收状态机

```mermaid
stateDiagram-v2
    [*] --> Received
    Received --> Validating
    Validating --> Rejected: 格式或引用非法
    Validating --> Duplicate: 已接收的等价原始包
    Validating --> Conflict: 同ID异内容
    Validating --> Transaction: 新场次
    Transaction --> Durable: COMMIT成功
    Transaction --> Retry: 写入失败
    Duplicate --> ACK
    Durable --> ACK
    Durable --> Refresh
    Refresh --> Relay
    Refresh --> Analytics
    Refresh --> BackupPending
    Conflict --> Quarantine
    Retry --> [*]
    ACK --> [*]
```

### 手表接收规则

| 输入情况 | 手机处理 |
|---|---|
| 首次收到 v1 | 事务保存正文、原始包、索引、回执 |
| 同一原始 v1 再次发送 | 幂等确认 |
| 手机已编辑为 v2，手表补传原始 v1 | 保留 v2，重新 ACK |
| 手机已编辑为 v3，晚到原始 v1 | 同上 |
| 同 UUID 同源版本但原始内容不同 | 进入冲突核对，保留双方 |
| 非法 UUID、跨场引用、无效枚举 | 拒绝并显示错误 |
| 本地磁盘写入失败 | 不 ACK，保留 Watch 副本 |

现有手表发送的是结束后的场次快照。首轮不假设手表具备远程修改已提交场次的能力。

未来出现高版本手表修订时，仅在手机尚未编辑且能确认来源一致时自动接受，否则进入冲突核对。

同 ID 异内容的异常包必须完整保存到冲突区，才可视为手机已接管。若无法保存，禁止确认，并避免旧的 ID 回执被再次发送。

## 4.8 编辑与 HTTP 回执防覆盖

下面这条序列必须成为 Step 2 的关键单测。

```text
T0  Watch 原始场次 v1 入库
T1  Windows 开始上传 v1
T2  用户离线填写 sRPE，手机提交 v2
T3  用户纠正红线把数，手机提交 v3
T4  Windows 返回 v1 上传成功
T5  手机丢弃过期回执
T6  Windows 上传 v3
T7  v3 成功，仅更新备份状态
```

关键实现采用条件更新。

```sql
UPDATE backup_jobs
SET state = 'confirmed',
    acked_revision = ?,
    acked_digest = ?,
    last_success_ms = ?
WHERE entity_id = ?
  AND kind = ?
  AND target_id = ?
  AND wanted_revision = ?
  AND wanted_digest = ?
  AND lease_id = ?;
```

如果更新行数为 0，说明任务已经过期。

成功和失败回执都必须执行同样的版本检查。

**网络任务不得调用 `saveSession(oldEntry)`。**

### 一次编辑的完整事务

```text
BEGIN IMMEDIATE
  读取当前 Session
  校验 expectedRevision
  应用 Patch
  校验一致性
  重建受影响 Problem 状态
  syncVersion + 1
  localRevision + 1
  更新正文和索引
  更新列表摘要
  合并最新备份意图
COMMIT

发布 StoreChange
必要时重新生成 Watch 快照
```

空修改直接返回原对象，不增加版本。

sRPE 合法范围 `1...10`，备注去首尾空白，清空后保存为 `nil`。

序列化时吸收参考分支做法：

- v1 保持旧编码行为；
- v2 及以后主动清空评分或备注时明确编码 `null`；
- 保留其他未修改的原始字段。

## 4.9 S6 逐条纠错与误触恢复

### 可以直接修改的内容

| 操作 | 本地行为 |
|---|---|
| 改把数 | 更新 `attemptCount` 并重新映射 `attemptBucket` |
| 改结果 | 更新 Attempt，重算对应 Problem 状态 |
| 改色带 | 更新 code、label、nominalV，失效旧 effectiveV |
| 改仰角 | 更新本场对应 Problem 快照 |
| 改风格、技术 | 去重，每类最多两个 |
| 软删误触 | 写入 `undoneAt` |
| 恢复误撤回 | 清空 `undoneAt`，重算线路状态 |

色带、仰角和标签当前属于 `SyncProblemInput`。同场同线多条记录共享这些信息，编辑时应提示「将同时影响本场该线路的其他记录」。

跨场续磕线路的身份字段需要额外保护。首轮不允许将一条历史共享线路通过单场纠错悄悄改成另一条线路。

### 改馆规则

改馆是一项高风险业务编辑，因为 `problemId` 可能跨场复用。

首轮采用明确约束：

- 本场线路均没有跨场引用时，允许直接改馆；
- 目标岩馆色标相同且语义一致时允许匹配；
- 色标体系不同，必须提供明确的映射；
- 需要同时更新 Session 和所有关联 Problem 的 `gymId`；
- 存在跨场引用时，禁止仅修改这一场造成一条线路跨馆。

后续再实现跨场批量纠错或拆分错误关联。

### 软删与恢复的特殊情况

假如旧未完攀线路 A 在本场被续磕完攀：

```text
旧场 A：未完攀 4 把
本场 A：续磕 1 把完攀
```

软删本场记录后，接力条必须恢复旧场的 A，累计仍为 4 把。

恢复该记录后，A 再次离开接力条。

如果本场所有有效记录都被撤回，场次仍保留，详情显示「暂无有效攀爬记录」。

## 4.10 Relay Engine 完整重算

本次不建议维护一张需要手动增减的现役待续线事实表。

使用历史完整重算，当前自用数据量足以支撑。未来若性能需要，再缩小到受影响的 `problemId`。

### 计算顺序

1. 加载必要的历史缺口 `relay_seeds`。
2. 按 `problemId` 聚合本地场次。
3. 排除所有 `undoneAt != nil` 的记录。
4. 按实际 `recordedAt`、场次开始时间、场次 ID、原始序号确定顺序。
5. 累加每条线路的有效本次把数。
6. 取最后一条有效记录确定线路结果。
7. 当前结果为完攀时移出接力条。
8. 已手动归档的线路移出接力条。
9. 保留 `.projecting`，按 `RelayLine.newestFirst` 排序。
10. 生成完整 Watch 快照。

### 归档规则

归档必须独立于训练正文：

```text
用户归档
   ↓
检查该线仍未完攀
   ↓
检查最近尝试时间没有变化
   ↓
持久化 problem_archives
   ↓
重新推导 Relay
   ↓
发送 Watch 最新快照
   ↓
Windows 归档备份可选
```

手动归档不减少历史训练的未完攀数和有效把数。

30 天未尝试只提供清理提示，不自动归档。

重复归档幂等。已完攀线路拒绝归档。

## 4.11 Watch 快照与容量处理

现有协议：

```text
session_sync_v1
gym_create_v1

gymsLzfse
problemsLzfse
ackedSessionIds
ackedGymIds
updatedAt
```

`WatchSyncProtocol.swift:19–20` 已实现每类最多 64 个 ACK，以及 60 KiB 的本项目上下文预算。

### Core 正常路径

继续复用：

```swift
WatchSyncProtocol.buildPhoneContext(
    projects: localRelay,
    gyms: localGyms,
    ackedSessionIds: recentSessionReceipts,
    ackedGymIds: recentGymReceipts
)
```

发送触发点：

- 新场次入库；
- 成功修改影响接力条的记录；
- 归档、恢复；
- 岩馆目录变更；
- 整库导入完成；
- Watch 激活、安装状态变化和重新连接。

单独补填 sRPE 或备注无需重新计算接力条。

`updateApplicationContext` 会替换上一份上下文，因此每次发送完整最新状态，并串行化发布顺序。参考 [Apple WatchConnectivity 上下文说明](https://developer.apple.com/documentation/watchconnectivity/wcsession/updateapplicationcontext%28_%3A%29)。

### Core 可靠性补丁

保留 `session_sync_v1` 和 `gym_create_v1`，增加可选的接力快照身份字段：

```text
snapshotID
snapshotRevision
snapshotTransferRequired
```

一旦现有压缩结果超出预算：

1. ACK 仍然正常发送。
2. 不截断线路目录。
3. 保留 Watch 已有目录。
4. 通过 `transferFile` 传输完整压缩快照。
5. Watch 只应用与当前宣布的 `snapshotID` 匹配的文件。
6. 文件和上下文无论谁先到，都允许暂存、核对后再应用。
7. 对过期快照直接丢弃。
8. 手表本地未确认训练继续覆盖到手机快照之上。

若文件接收涉及 `WCSessionFile`，必须在代理回调返回前同步移动到自身临时目录，再异步处理，遵循 [Apple 文件接收说明](https://developer.apple.com/documentation/watchconnectivity/wcsessionfile/fileurl)。

旧版 Watch 能继续使用原有正常路径，超容量时保留旧目录并明确提示升级或重试。

这项补丁建议放在 Step 2 后半段，独立提交，便于人工决定是否随首轮合入。

---

# 五、Windows Backup 与 Step 2 精确实施清单

## 5.1 Windows 的新定位

设置提供三个模式：

```swift
enum WindowsBackupMode: String, Codable {
    case disabled
    case manual
    case automatic
}
```

- `disabled`：不发起网络请求；
- `manual`：用户主动触发；
- `automatic`：前台激活、有变更或到达重试时间时执行。

默认关闭，旧地址仍保留。

未启用时，不显示遍布列表的橙色「同步失败」，也不把未配置服务器当成故障。

### 备份执行顺序

```text
新增及校准岩馆
    ↓
待备份训练，按历史顺序
    ↓
待归档线路
```

复用基线已有能力：

- `/api/health`
- `POST /api/gyms`
- `PUT /api/gyms/:id`
- `POST /api/sync/session`
- 遇到缺馆时自动补建并重试一次。

重试采用指数退避，建议 15 秒、60 秒、5 分钟、30 分钟，后续封顶。恢复前台和手动触发允许提前重试。

### 必须明确处理服务端版本差异

| 能力 | 基线 `49ee0fb` | `finish-sync` 参考分支 |
|---|---|---|
| 场次上传 | 支持 | 支持 |
| 岩馆建档、校准 | 支持 | 支持 |
| 防止低版本覆盖 | 不完整 | 支持 |
| 同版本内容冲突检测 | 无 | v2 起支持 |
| 独立线路归档接口 | 无 | 支持 |
| 已有场次改馆 | 约束较弱 | 明确拒绝冲突 |

**Step 2 不应该假设 Windows 已经部署了参考分支。**

建议实现 `BackupCapabilities`，默认按基线能力运行。

基线服务器：

- 允许既有场次备份；
- 发送前可核对已存在场次版本；
- 明确较高远端版本时停止并报告；
- 禁止将远端结果自动合并回手机；
- 不支持的归档保留为本机有效状态；
- 远端同版本冲突或改馆冲突显示专门提示。

仅凭当前基线接口不能彻底保证多客户端写入下的 Windows 副本一致性。该限制需要显示在设置页，后续可以独立移植参考分支服务端保护。

整库 JSON 是本轮完整恢复载体。Windows API 暂时只能保证其实际支持的数据范围。

---

## 5.2 Step 2 文件级实施清单

### A. `watch/Shared/`

| 文件 | 操作 | 工作内容 |
|---|---|---|
| `SyncModels.swift` | 小改 | 吸收 v2 评分、备注显式 null 编码，提供不可变 Session 复制辅助方法 |
| `SyncDisk.swift` | 保留 | 继续服务 Watch 和旧文件读取 |
| `RelayLine.swift` | 保留 | 保持既有合并兼容及排序规则 |
| `WatchSyncProtocol.swift` | 小改 | 可选快照身份、超容量文件回退契约 |
| `GymLocation.swift` | 保留 | 无须重写 |
| `GymMatcher.swift` | 保留 | 无须重写 |
| `DefaultGyms.swift` | 保留 | 不修改种子和服务器一致性 |

`AttemptBucket.completed(in:)` 目前位于 `WatchApp/ClimbDraft.swift`，手机端无法直接复用。

建议把纯粹的把数映射方法移动到 `Shared/SyncModels.swift` 的扩展，手表显示文案方法继续留在原位置。避免重复定义。

### B. `watch/iOSApp/Domain/` 新增

| 文件 | 内容 |
|---|---|
| `SessionDocument.swift` | 单场正文、原始手表包、版本、岩馆快照 |
| `SessionQuery.swift` | 筛选、分页和列表读取模型 |
| `SessionPatch.swift` | 编辑命令、三态字段、改馆映射 |
| `SessionAnalysis.swift` | 单场统计 DTO、时间轴、画像 |
| `BackupModels.swift` | 任务、状态、回执、能力 |
| `LibraryTransferModels.swift` | 备份 Envelope、导入预览、恢复报告 |
| `StoreContracts.swift` | Repository 协议、错误和变更事件 |

### C. `watch/iOSApp/Storage/` 新增

| 文件 | 内容 |
|---|---|
| `SQLiteDatabase.swift` | 打开关闭、参数绑定、查询、事务、错误转换 |
| `SQLiteMigrations.swift` | Schema v1、版本升级、索引 |
| `PhoneStore.swift` | 唯一数据库 Actor、初始化与事务入口 |
| `PhoneStore+Sessions.swift` | 场次接收、查询、索引更新 |
| `PhoneStore+Gyms.swift` | 岩馆维护、种子合并 |
| `PhoneStore+Backup.swift` | 备份任务领取、条件回执及重试 |
| `PhoneStore+Relay.swift` | 线路引用查询、归档和旧快照 |
| `LegacyMigration.swift` | 旧文件兼容、迁移报告和幂等 |
| `PayloadCodec.swift` | 统一持久化编码、摘要和格式校验 |

SQLite 封装保持小而直接，所有 SQL 使用参数绑定，所有 statement 正确释放。

### D. `watch/iOSApp/Services/` 新增

| 文件 | 内容 |
|---|---|
| `SessionValidator.swift` | ID、引用、字段、标签和把数检查 |
| `SessionEditor.swift` | 纯 Swift Patch 应用和状态重建 |
| `SessionAnalytics.swift` | 统一总览、色带和技术统计 |
| `TimelineEngine.swift` | 时间轴、间隔、事件徽章 |
| `HighlightEngine.swift` | 结构化高光与摘要 |
| `PhoneRelayEngine.swift` | 完整历史重算 |
| `LibraryTransferService.swift` | 整库导出、预检、合并和恢复 |
| `BackupWorker.swift` | 单实例上传调度与退避 |
| `WatchRelayBridge.swift` | WCSession 接收、ACK、完整快照推送 |
| `HeartRateProvider.swift` | 可选 HealthKit 样本读取接口 |
| `HealthKitHeartRateProvider.swift` | Stretch，真实样本查询 |

### E. `watch/iOSApp/ViewModels/` 新增

```text
LibraryViewModel.swift
SessionDetailViewModel.swift
PostClimbViewModel.swift
AttemptEditorViewModel.swift
RelayViewModel.swift
GymDirectoryViewModel.swift
BackupSettingsViewModel.swift
```

### F. 当前 iOS 文件

| 文件 | 操作 |
|---|---|
| `ClimbProbeApp.swift` | 建立组合入口，注入 Store、Services、ViewModels |
| `iOSSyncCoordinator.swift` | 缩减为兼容外观层，逐步退出数据管理 |
| `ServerSyncClient.swift` | 改造 HTTP 备份适配器，校验响应 ID 与能力 |
| `ContentView.swift` | 最小化接线，保留当前界面可运行 |
| `AddGymSheet.swift` | 改为调用本地岩馆服务，更新服务器依赖文案 |
| `iOSLocationHelper.swift` | 保留 |
| `Info.plist` | 保留权限，更新过时的 Phase 0 用途说明 |
| `iOSApp.entitlements` | 保留 |

建议额外新增：

```text
watch/iOSApp/AppEnvironment.swift
watch/iOSApp/LibraryFileDocument.swift
```

分别负责依赖组装和系统文件导入导出接线。

### G. Watch 与工程配置

| 文件 | 操作 |
|---|---|
| `watch/WatchApp/ClimbDraft.swift` | 移出可共享的把数映射方法 |
| `watch/WatchApp/WatchSessionStore.swift` | 必要的快照版本和超容量文件接收支持 |
| `watch/WatchApp/ClimbWorkoutManager.swift` | 保留 |
| `watch/WatchApp/ClimbRecordingView.swift` | 保留 |
| `watch/project.yml` | iOS target 链接系统 `libsqlite3.tbd` |
| `.github/workflows/build-unsigned-ipa.yml` | 增加手机数据层纯 Swift 测试 |
| `.github/workflows/server-ci.yml` | 原则上保留 |

XcodeGen 已经通过目录引用覆盖 `Shared` 和 `iOSApp`，新增子目录不需要逐文件登记。

建议工程级改动仅为 iOS target 增加：

```yaml
dependencies:
  - sdk: libsqlite3.tbd
  - target: ClimbProbeWatch
    embed: true
    codeSign: false
```

不修改 Bundle ID、最低版本、签名模式和 HealthKit Entitlements。

---

## 5.3 建议实施顺序

| 顺序 | 工作包 | 完成条件 |
|---|---|---|
| P0 | 补充实施规格 | 冻结范围、字段和 AC |
| P1 | 统计与编辑领域模型 | 纯 Swift 测试可运行 |
| P2 | SQLite、迁移、CRUD | 旧文件可完整导入 |
| P3 | 接收、版本保护、ACK | Windows 关闭仍能独立入库 |
| P4 | Relay Engine、归档、回推 | 双端接力脱离 Windows |
| P5 | 整库导出、恢复 | 新库恢复后数据一致 |
| P6 | Windows Backup | 回执无法覆盖本地编辑 |
| P7 | ViewModels、最小接线 | 现有 App 编译并能走通核心入口 |
| P8 | CI、真机验收和文档 | 核心验收全绿后再考虑合并 |

建议原子提交：

```text
docs(ios): define phone-first storage and acceptance criteria
feat(ios): add session analysis and editing domain
feat(ios): persist sessions and gyms in sqlite
feat(ios): migrate legacy phone data safely
feat(sync): acknowledge watch sessions after local commit
feat(ios): derive relay lines from local history
feat(ios): support verified library export and restore
feat(sync): isolate optional windows backup
feat(ios): expose phone-first view models
test(ios): cover migration recovery and stale acknowledgements
ci(ios): run phone data-layer checks on macos
```

### Step 2 前端红线

> **Step 2 只负责数据层、业务服务、ViewModel、单元测试和最小必要接线。**

允许：

- 修改现有按钮的数据来源；
- 使同步开关真正生效；
- 提供简单的导入导出入口；
- 提供最小编辑入口以便真机验收；
- 使用系统 Form、List、Sheet 完成调试性功能操作。

禁止：

- 重做完整视觉系统；
- 精雕复杂 SwiftUI 图表；
- 重写手表录入界面；
- 将 Figma 假数据硬编码进生产 App；
- 为未设计的页面提前增加大量 UI 组件；
- 合并整个 `codex/finish-sync` 分支。

---

# 六、测试与验证策略

## 6.1 测试组织

继续沿用当前仓库的 `@main` + `precondition` 轻量测试方式。

```text
watch/Tests/
├── RecordingTests.swift
├── LayoutPreview.swift
├── PhoneBackendTests.swift
└── Phone/
    ├── PhoneFixtures.swift
    ├── PhoneStoreTests.swift
    ├── LegacyMigrationTests.swift
    ├── SessionEditorTests.swift
    ├── SessionAnalyticsTests.swift
    ├── TimelineTests.swift
    ├── PhoneRelayTests.swift
    ├── BackupRaceTests.swift
    ├── LibraryTransferTests.swift
    └── WatchBridgeTests.swift
```

`PhoneBackendTests.swift` 作为唯一新增的测试入口：

```swift
@main
struct PhoneBackendTests {
    static func main() async throws {
        try await PhoneStoreTests.run()
        try await LegacyMigrationTests.run()
        try SessionEditorTests.run()
        try SessionAnalyticsTests.run()
        try TimelineTests.run()
        try PhoneRelayTests.run()
        try await BackupRaceTests.run()
        try await LibraryTransferTests.run()
        try await WatchBridgeTests.run()

        print("Phone backend checks passed")
    }
}
```

## 6.2 必须覆盖的测试矩阵

| 编号 | 测试内容 | 核心断言 |
|---|---|---|
| DB-01 | 空库初始化 | 表、版本、18 家种子正确 |
| DB-02 | 重复初始化 | 不重复插入 |
| DB-03 | 时间倒序及游标 | 同时间戳不漏、不重 |
| DB-04 | 岩馆与待补录筛选 | 返回正确集合 |
| DB-05 | 事务中途失败 | 正文、索引、回执均回滚 |
| DB-06 | 重启重新打开 | 已保存数据一致 |
| MG-01 | 原版旧队列 | queued/synced/failed 均导入 |
| MG-02 | 新馆和校准操作 | 三种旧操作均保留 |
| MG-03 | finish-sync 旧格式 | `climbsUploaded`、archives 可读 |
| MG-04 | 单文件损坏 | 其他数据正常导入 |
| MG-05 | 重复迁移 | 不重复记录、不重复把数 |
| MG-06 | 旧远端待续线 | 保留缺失历史且不重复累计 |
| ED-01 | sRPE 修改 | 1–10 合法，越界拒绝 |
| ED-02 | 清空评分与备注 | v2+ 正确编码 null |
| ED-03 | 旧编辑页面提交 | revision 冲突 |
| ED-04 | 修改把数和结果 | bucket、状态同步更新 |
| ED-05 | 改色带 | V 值及历史快照一致 |
| ED-06 | 标签 | 每类最多两个且不能重复 |
| ED-07 | 软删、重启、恢复 | 历史和复盘恢复 |
| ED-08 | 改馆 | 无跨场引用可改，跨场串线拒绝 |
| AN-01 | 同场多次尝试 | 线路数、记录数、把数正确 |
| AN-02 | 续磕一把 | 不计 Flash |
| AN-03 | gt7、未知把数 | 精度和下界正确 |
| AN-04 | 时长与暂停 | 不虚构热身 |
| AN-05 | 岩馆色标 | 真实色序、零记录色带 |
| AN-06 | 时间轴 | 撤回、乱序、同时间戳正确 |
| AN-07 | 心率缺失 | 无崩溃、无虚假曲线 |
| AN-08 | 技术画像 | 多标签和未标注正确 |
| AN-09 | 高光 | 同一输入稳定产生相同结果 |
| RL-01 | 跨场续磕 | 3 把加 2 把等于 5 把 |
| RL-02 | 乱序补传 | 旧未完攀不能复活已完攀 |
| RL-03 | 撤回续磕 | 恢复之前线路和时间 |
| RL-04 | 归档及恢复 | 重启、重传后状态正确 |
| RL-05 | 修改历史把数 | 累计数据重新计算 |
| RL-06 | 不同岩馆 | 无串线 |
| SY-01 | v1 → v2 → v1 | 手机 v2 保持不变 |
| SY-02 | 迟到成功回执 | 新版本仍待备份 |
| SY-03 | 迟到失败回执 | 新版本不被标记失败 |
| SY-04 | 切换服务器 | 旧目标回执无效 |
| SY-05 | 备份关闭 | 零网络请求 |
| SY-06 | 磁盘写入失败 | 无 Watch ACK |
| SY-07 | 重复 Watch 消息 | 数据幂等 |
| SY-08 | ACK 超过 64 条 | 后续批次可继续完成 |
| SY-09 | 快照超过预算 | 无部分目录覆盖 |
| IO-01 | 整库导出恢复 | 正文、岩馆、归档一致 |
| IO-02 | 重复导入 | 结果幂等 |
| IO-03 | JSON 损坏 | 原库无变化 |
| IO-04 | 未知高版本 | 明确拒绝 |
| IO-05 | 同 ID 异内容 | 明确冲突 |
| IO-06 | 恢复中途失败 | 现役库可恢复 |

建议使用可暂停的 `FakeBackupAdapter` 精确模拟网络请求挂起期间发生编辑。不要使用不稳定的随机 `sleep` 猜测并发时间。

## 6.3 Windows 本地静态检查

当前宿主机未找到 `swiftc`，不具备本地 iOS 编译条件。

Step 2 可以执行：

```powershell
git status --short
git diff --check
git diff --stat

git diff 49ee0fb -- watch/project.yml
git diff 49ee0fb -- watch/Shared
git diff 49ee0fb -- watch/WatchApp
git diff 49ee0fb -- watch/iOSApp
```

人工重点检查：

- 新增文件被正确纳入 target；
- 测试入口没有进入 App target；
- Shared 没有引用 iOS 专属模块；
- 纯统计层没有导入 WatchConnectivity；
- HTTP 请求结束后没有重新保存旧训练正文；
- 无真实数据库路径进入测试；
- 无生产数据被覆盖；
- SQLite statement 和错误路径完整。

本地静态检查不能替代真实 Swift 编译。

## 6.4 macOS CI

当前 `.github/workflows/build-unsigned-ipa.yml` 使用 `macos-15`，存在两条独立的 `swiftc` 编译路径和 XcodeGen Release 构建。

原有录入测试和布局预览继续保留。

新增测试步骤建议采用以下形态：

```bash
xcrun swiftc -swift-version 5 \
  watch/Shared/{SyncModels,SyncDisk,RelayLine,WatchSyncProtocol,DefaultGyms}.swift \
  watch/iOSApp/Domain/*.swift \
  watch/iOSApp/Storage/*.swift \
  watch/iOSApp/Services/{SessionValidator,SessionEditor,SessionAnalytics,TimelineEngine,HighlightEngine,PhoneRelayEngine,LibraryTransferService,BackupWorker}.swift \
  watch/Tests/Phone/*.swift \
  watch/Tests/PhoneBackendTests.swift \
  -lsqlite3 \
  -o "$RUNNER_TEMP/phone-backend-tests"

"$RUNNER_TEMP/phone-backend-tests"
```

具体编译清单以实现后的模块依赖为准。平台相关的 WCSession 和 HealthKit 适配器使用协议隔离，在纯测试中注入 Fake。

继续通过：

```text
XcodeGen
→ Release iOS + Watch build
→ Watch 嵌入检查
→ Bundle ID 检查
→ HealthKit Entitlements 检查
→ unsigned IPA 打包
```

如果修改了默认岩馆种子或服务端文件，则同步运行 Node.js 24 下的 TypeScript/Vitest 门禁。

## 6.5 真机实测清单

| 场景 | 通过标准 |
|---|---|
| 完全关闭 Windows | Watch 训练仍进入手机并正常复盘 |
| 手机没有互联网，蓝牙可用 | Watch ACK 正常 |
| Watch 离线完成两场 | 重连后无重复入库 |
| 训练后立即杀掉手机 App | 重启数据完整 |
| 修改评分后再次杀进程 | 修改保持 |
| 旧线归档 | 下次训练接力条消失 |
| 误删完攀记录 | 待续线恢复 |
| 恢复误删 | 待续线再次消失 |
| 手表不可达时改馆、新增馆 | 重连后目录正确 |
| 模拟 Windows 请求中修改 | 新数据不被回执覆盖 |
| 整库导出后导入隔离的新库 | 数量、内容、历史与接力一致 |
| 心率不可读 | 其他复盘正常 |
| 超容量快照 | 完整目录最终送达 |

手表涉及接力、录入、HealthKit 的既有真机验收要求继续有效，不将 CI 通过等同于真机验收。

---

# 七、Step 3 · Figma 前端预览契约

## 7.1 产品信息架构

我建议手机首屏直接进入训练记录，主导航采用三个入口。

```text
训练
├── 场次列表
│   ├── 岩馆筛选
│   └── 单场复盘
│       ├── 爬后补录
│       ├── 单条纠错
│       └── 撤回记录

待续
├── 当前待续线路
├── 按馆筛选
└── 已归档

我的
├── 岩馆管理
├── Watch 连接
├── 整库备份与恢复
└── Windows 可选备份
```

训练记录占据首屏主要空间。

Windows 服务地址、连接测试和网络错误下沉到设置，不与核心训练数据抢夺视觉注意力。

### 推荐的视觉方向

- 暗色运动工具，延续 Watch 的黑色背景与粉镁色文字；
- 色带直接采用岩馆真实颜色；
- 核心数据使用等宽数字；
- 减少重复卡片和装饰；
- 同一屏内允许出现足够多的数字、条形图和事件；
- 红色优先留给岩馆色带及真正需要注意的错误；
- 数据缺失使用中性的「—」与说明。

不需要将每项指标都做成彩色仪表盘。

---

## 7.2 页面与组件清单

建议 Step 3 制作 **6 个主要页面、4 个弹层、关键状态变体**。

| 页面 | 数据来源 | 核心内容 |
|---|---|---|
| 01 场次列表 | `SessionPage` | 最近训练、馆筛选、待补录、历史 |
| 02 单场深度复盘 | `SessionAnalysis` | 总览、色带、时间轴、心率、技术、高光 |
| 03 待续线路 | `[RelayLine]` | 当前线路、累计把数、最近尝试、归档 |
| 04 岩馆管理 | `[GymRecord]` | 位置、色标、校准、新增、停用 |
| 05 数据与备份 | `BackupSettingsState` | 整库备份、Windows 设置、Watch 状态 |
| 06 导入预览 | `ImportPreview` | 数据数量、冲突、合并或完整恢复 |

弹层：

1. 爬后补录；
2. 单条记录纠错；
3. 岩馆选择及色标映射；
4. 归档或软删确认。

---

## 7.3 Screen 01 · 场次列表

推荐结构：

```text
训练                                 筛选

待补录  2 场
──────────────────────────

今天 · 12月19日

岩浪攀岩 · 博今商务广场店
19:00 — 20:36                  90 min

7 / 9 完攀       25 把       3 Flash
● ● ● ● ● ● ● ○
最高 红 V4–V5

待填 sRPE                 已保存在本机

──────────────────────────

12月16日 · 周三

UPPER 攀岩 · 南光店
20:05 — 21:32                  82 min

8 / 12 完攀      32 把       2 Flash
最高 紫                         sRPE 8
```

字段绑定：

```text
gymName
startedAt
durationSec
sentCount
unfinishedCount
flashCount
tries
highestSentBand
srpe
hasNotes
backup
```

交互状态：

- 没有历史训练；
- 正在迁移旧数据；
- 待补录；
- Windows 未启用；
- Windows 已启用但离线；
- 特定岩馆无训练；
- 旧数据需要核对。

备注缺失可筛选，但不强制要求填写。

---

## 7.4 Screen 02 · 单场深度复盘

**这是 Step 3 投入最多精力的页面，建议制作完整滚动长图。**

### Block A · 场次头部

```text
‹ 训练                            编辑

岩浪攀岩
博今商务广场店

12月19日 周六 · 19:00–20:36

       7 / 9
       线路完攀

3 Flash       2 续磕通关       25 把

最高完攀    ● 红  V4–V5
```

### Block B · 关键指标

```text
有效训练        自然经过         主观强度
90 min         96 min          待补录

平均心率        最高心率         活动热量
138 BPM        174 BPM         486 kcal
```

热身未记录时不显示虚构拆分。保留折叠行「热身时长 · 未记录」。

### Block C · 今日高光

```text
上次没过的红线，今晚回来第一把拿下。

紫线累计尝试 9 把，留到下次继续。
```

点击高光跳转到相应时间轴事件。

### Block D · 色带战绩

每一行使用实际色块配合数字和分段条形图。

```text
             Flash   多次完攀   未完攀   均把
粉 V0–V1       1        0        0      1.0
绿 V1–V2       1        0        0      1.0
黄 V2–V3       1        1        0      1.5
橙 V3–V4       0        1        0      5.0
红 V4–V5       0        2        0      2.0
紫 V5–V6       0        0        1      9.0
蓝 V6–V7       0        0        1      2.0
黑 V7–V7+      0        0        0       —
```

点击某一色带，过滤下方对应时间轴。

### Block E · 心率与事件

```text
心率

138 平均                      174 最高

[ 实际心率曲线 / 样本缺失状态 ]

19:00          19:48          20:36
        ●  ●  ●    ●   ●  ●
```

真实样本不可用时：

```text
本场暂无可读取的逐点心率
已保留手表记录的平均和最高心率
```

禁止绘制推测曲线。

### Block F · 时间轴

建议采用左侧时间、中间色带、右侧结果和把数的密集列表。

```text
时间轴                       11 条有效

19:08  ● 粉  直壁          Flash
       │ 6 分钟
19:14  ● 绿  Slab          Flash
       │ 7 分钟
19:21  ● 黄  直壁          2 把完攀
       │ 8 分钟
19:29  ● 橙  小仰角        3 把未完攀
       │
19:40  ● 红  大仰角        1 把续磕通关
            老线通关 · 本场最高

19:47  ● 橙  小仰角        再试 2 把完攀
       │ 15 分钟 · 长间隔

20:02  ● 紫  大仰角        4 把未完攀
...
20:36  ● 紫  大仰角        再试 5 把
            累计 9 把 · 待续

查看 1 条已撤回记录
```

点击每个事件进入纠错弹层。

### Block G · 地形与技术

```text
地形         尝试     完攀     完攀率
直壁          3        3       100%
Slab          2        2       100%
小仰角        1        1       100%
大仰角        2        1        50%
屋檐          1        0         0%
```

技术标签适合用小型条形图，单独标示未标注数量。

### Block H · 本场待续

```text
● 紫 V5–V6    大仰角     9 把    归档
● 蓝 V6–V7    屋檐       2 把    归档
```

归档后历史统计不变，行状态更新为「已归档」。

---

## 7.5 Screen 03 · 待续线路

数据源使用 `RelayLine`，补充本地目录和历史索引。

```swift
struct RelayRow: Identifiable {
    let id: String
    let gymName: String
    let band: GradeBand?
    let angle: WallAngle
    let priorAttempts: Int
    let lastAttempt: Date
    let lastSessionID: String?
    let isStale: Bool
}
```

示例：

```text
待续线路                          12

[全部岩馆] [岩浪] [UPPER] [香蕉]

今天

● 紫 V5–V6       大仰角
岩浪攀岩         累计 9 把

● 蓝 V6–V7       屋檐
岩浪攀岩         累计 2 把

──────────────────────

超过 30 天未尝试                 3
```

左滑归档、点击进入最近一次复盘、已归档列表支持恢复。

状态：

- 暂无待续；
- 已更新至手机，等待手表连接；
- 手表快照容量超限；
- 岩馆已停用；
- 旧快照缺少完整历史。

---

## 7.6 弹层 · 爬后补录

吸收参考分支 `PostClimbSheet.swift` 的产品思路。

```text
爬后补录                           保存

主观强度                7 / 10 · 吃力

[1] [2] [3] [4] [5]
[6] [7] [8] [9] [10]

清除评分

身体感受 · 可选
[手指紧绷] [皮肤磨损] [肩背疲劳]
[手腕不适] [肘部不适] [指节/滑车微痛]

备注
红线换右脚后终于过了。
紫线最后一手还没找到发力方式。

所属岩馆
岩浪攀岩 · 博今商务广场店          更改
```

底部保存状态：

```text
已保存到本机
```

若 Windows 已开启且当前离线，可增加次级信息「将在连接后自动备份」。

---

## 7.7 弹层 · 单条纠错

```text
修改记录                           保存

19:29 · 橙 V3–V4

色带
● ● ● ● ● ● ● ●

结果
[完攀] [未完攀]

本次把数
          −     3     +

仰角
[Slab] [直壁] [小仰角] [大仰角] [屋檐]

风格 · 最多 2 项
[协调] [平衡] [力量] [技巧] [耐力]

技术 · 最多 2 项
[Crimp] [Sloper] [Pinch] [肩背] [张力]

──────────────────────

撤回这条记录
```

如果是已有线路续磕，明确显示历史编号和累计把数。

「本次把数」和「历史累计把数」必须分开展示，避免用户将历史累计重新填进本次。

---

## 7.8 Screen 05–06 · 数据备份与恢复

设置页应清楚区分三个概念：

```text
本机训练库

46 场训练
631 条记录
21 家岩馆

──────────────────────

整库备份与恢复

上次已验证导出
12月16日 22:08

此后新增 2 场训练

[导出全部数据]
[从 JSON 文件恢复]

──────────────────────

Apple Watch

已配对 · 已安装
最近一次接收 20:37

──────────────────────

Windows 备份                  关闭

可选，将训练副本保存到电脑
```

启用 Windows 后展开服务器地址、连接测试、自动备份、失败重试。

导入预览：

```text
恢复训练库

VLoad-Backup-20261219-223015.json

文件校验通过
格式版本                 1
训练场次                46
岩馆                    21
待续线路                13
归档线路                 8

新增训练                44
内容相同                 2
需要核对                 0

○ 合并到当前训练库
○ 完整替换当前训练库

[确认恢复]
```

---

## 7.9 Figma 统一模拟数据

下面提供一组内部一致、可同时用于 Figma 和 Step 2 自动化测试的样本。

**这是模拟攀爬数据，岩馆及色带来自真实的 `DefaultGyms.swift` 种子。**

### 场次

```json
{
  "gymId": "yanlang",
  "gymName": "岩浪攀岩",
  "branchName": "博今商务广场店",
  "startedAt": "2026-12-19T11:00:00.000Z",
  "endedAt": "2026-12-19T12:36:00.000Z",
  "durationSec": 5400,
  "warmupDurationSec": null,
  "avgHr": 138,
  "maxHr": 174,
  "activeKcal": 486,
  "hrZones": null,
  "srpe": null,
  "notes": null,
  "syncVersion": 1,
  "backupState": "disabled"
}
```

显示时区为上海，训练时间 19:00–20:36。

### 逐条记录

以下字母是预览用线路别名。真实测试 Fixture 使用合法 UUID。

| 时间 | 线路 | 颜色 | 地形 | 本次把数 | 结果 | 备注 |
|---|---|---|---|---:|---|---|
| 19:08 | A | 粉 | 直壁 | 1 | 完攀 | Flash |
| 19:14 | B | 绿 | Slab | 1 | 完攀 | Flash |
| 19:21 | C | 黄 | 直壁 | 2 | 完攀 | 技巧 |
| 19:29 | D | 橙 | 小仰角 | 3 | 未完攀 | 张力 |
| 19:30 | X | 紫 | 屋檐 | 1 | 完攀 | 已撤回误触 |
| 19:40 | E | 红 | 大仰角 | 1 | 完攀 | 续磕，旧场已有 4 把 |
| 19:47 | D | 橙 | 小仰角 | 2 | 完攀 | 同场续磕 |
| 20:02 | F | 紫 | 大仰角 | 4 | 未完攀 | 力量、Crimp |
| 20:10 | G | 黄 | Slab | 1 | 完攀 | Flash |
| 20:23 | H | 红 | 直壁 | 3 | 完攀 | 平衡 |
| 20:30 | I | 蓝 | 屋檐 | 2 | 未完攀 | 张力 |
| 20:36 | F | 紫 | 大仰角 | 5 | 未完攀 | 续磕累计 9 把 |

### 由以上数据计算的固定期望值

| 指标 | 正确结果 |
|---|---:|
| 自然经过时间 | 96 分钟 |
| 有效训练 | 90 分钟 |
| 暂停 | 6 分钟 |
| 原始记录 | 12 |
| 有效记录 | 11 |
| 已撤回 | 1 |
| 去重线路 | 9 |
| 完攀 | 7 |
| Flash | 3 |
| 非 Flash 完攀 | 4 |
| 续磕通关 | 2 |
| 其中跨场通关 | 1 |
| 未完攀 | 2 |
| 有效把数 | 25 |
| 完攀率 | 77.8% |
| 最高完攀 | 红 V4–V5 |
| 最长相邻有效记录间隔 | 15 分钟 |
| 本场待续 | 紫 9 把、蓝 2 把 |

以上统计已经通过内存计算核对。

额外提供一个纠错测试：

> 撤回 19:47 的橙线 D 续磕完攀记录。

预期变化：

```text
有效记录     11 → 10
完攀          7 → 6
未完攀        2 → 3
有效把数     25 → 23
续磕通关      2 → 1
橙线 D       恢复至待续，累计 3 把
```

恢复该记录后，所有统计应回到原值。

### 岩浪真实色标

| 色带 | 标签 | 背景色 | 文字色 |
|---|---|---|---|
| 粉 | V0–V1 | `#E574A1` | `#111827` |
| 绿 | V1–V2 | `#79A878` | `#052E16` |
| 黄 | V2–V3 | `#EBD042` | `#111827` |
| 橙 | V3–V4 | `#F08420` | `#111827` |
| 红 | V4–V5 | `#C4243B` | `#FFFFFF` |
| 紫 | V5–V6 | `#A65EA8` | `#FFFFFF` |
| 蓝 | V6–V7 | `#5798D6` | `#0F172A` |
| 黑 | V7–V7+ | `#292328` | `#FFFFFF` |

Step 3 建议另外生成一份 UPPER 10 色和一份香蕉 8 色数字体系的状态变体，验证组件不依赖固定 V 级标签。

---

# 八、越界与权衡标记（次日人工复核清单）

以下汇总本报告所有重要架构选择及主动突破默认现状的决策。

| 编号 | 改了什么 | 为什么值得 | 影响面与回退成本 |
|---|---|---|---|
| **B01** | 手机持久化从 JSON 队列升级至原生 SQLite3 | 支持事务、索引、并发保护和恢复 | **中高**。迁移保留旧文件，旧版本无法直接读取新编辑 |
| **B02** | iPhone 成为训练与接力条权威来源 | 彻底解除 Windows 在线依赖 | **高**。Windows 手动改动不再自动传播回手机 |
| **B03** | 采用完整 Session 快照与关系索引 | 保护历史、复用现有传输模型 | **中**。部分字段有投影冗余，需要同事务维护 |
| **B04** | 保留原始 Watch 包 | 幂等补传、纠错追溯、冲突恢复 | **低**。增加本地存储占用 |
| **B05** | 升级 `syncVersion` 清空语义 | 区分未编辑和主动清除，复用参考分支 | **低**。需验证 v1 兼容和 v2 null |
| **B06** | 增加独立 `localRevision` 和条件回执 | 消除迟到请求覆盖用户编辑 | **中**。数据库和备份任务需要增加版本字段 |
| **B07** | 手动归档独立于场次正文 | 归档不会污染历史或被旧包复活 | **低**。基线服务器无法完整备份归档 |
| **B08** | Watch 上下文增加可选快照身份与文件回退 | 避免长期使用后目录容量耗尽 | **中高**。涉及双端通信，需要真机验证，可独立回退 |
| **B09** | 默认关闭 Windows 自动备份 | 未配置时零网络请求、零干扰 | **低**。旧用户需主动重新启用，保留旧地址 |
| **B10** | Windows 备份与整库恢复分离 | 当前服务端能力无法完整承载手机数据 | **中**。需要清晰区分副本状态与完整备份状态 |
| **B11** | 不自动应用 Windows 返回的馆表、待续线 | 防止远端旧数据反向覆盖手机 | **中**。现有拉取按钮需要移除或改为显式导入预览 |
| **B12** | 整库 JSON 包含敏感训练及健康摘要 | 满足自签用户迁移与可恢复性 | **中**。首轮明文 JSON，需明确隐私提示并由用户选择安全存放位置 |
| **B13** | 历史色标使用场次快照 | 后续修改岩馆色标不会重写历史 | **低**。新旧训练可能呈现不同色标定义 |
| **B14** | 限制跨场共享线路直接改馆 | 避免跨馆串线和历史破坏 | **中**。复杂纠错需后续独立流程 |
| **B15** | 对把数加入未知、下界精度 | 避免把旧 `gt7` 和 `.project` 伪装成精确数据 | **低**。部分旧场次统计显示更保守 |
| **B16** | 单场统计按线路去重 | 符合真实攀爬复盘口径 | **低**。与旧页面显示的记录条数可能不同 |
| **B17** | 暂不推定热身、真实休息和在墙时长 | 现有采集字段不足以支撑可靠计算 | **低**。未来补充手表阶段采集后开放 |
| **B18** | 心率波形只做 Stretch | 控制 HealthKit 授权及样本同步风险 | **低**。摘要功能不受影响 |
| **B19** | 7 把死磕、15 分钟长间隔、30 天清理提示 | 提供首轮有用的节奏和高光标记 | **极低**。产品阈值可集中修改 |
| **B20** | 首轮保留服务端基线，不整分支合并 | 避免将服务器迁移和手机重写绑定 | **低**。远端严格版本保护仍需后续独立落地 |

### 明确保留的护栏

| 项目 | 决策 |
|---|---|
| iOS 最低版本 | 保留 16.0 |
| watchOS 最低版本 | 保留 10.0 |
| Swift 语言模式 | 保留 5 |
| 第三方依赖 | 继续零依赖 |
| Bundle ID | 不变 |
| HealthKit Entitlements | 不变 |
| 无签名 IPA 构建链 | 保留 |
| Watch 核心场次消息 v1 | 保留 |
| 手表训练录入交互 | 保留 |
| Windows 现有 API | 兼容 |
| 多月负荷分析 | 延后 |

---

# 九、交接验收标准

建议下一棒将以下内容直接作为本次独立切片的 AC。

- [ ] **AC-1** Windows 完全关闭，Watch 新场次可进入手机持久化库并收到 ACK。
- [ ] **AC-2** 重启手机 App 后，训练、评分、备注、纠错及归档均保持一致。
- [ ] **AC-3** 场次列表支持时间倒序、岩馆筛选、待补录识别与备份状态。
- [ ] **AC-4** 本报告统一模拟数据精确产生 9 条线、7 条完攀、3 条 Flash、25 把。
- [ ] **AC-5** 单条软删和恢复能正确重算所有统计与 Watch 接力条。
- [ ] **AC-6** 归档未完攀线路后无需 Windows，手表能够接收最新完整快照。
- [ ] **AC-7** 手表重复补传及旧网络回执无法覆盖手机新版本。
- [ ] **AC-8** 所有旧 JSON 格式能够迁移，异常文件有明确报告且原始数据保留。
- [ ] **AC-9** 整库导出后可在空库恢复，正文、岩馆、撤回、归档、接力一致。
- [ ] **AC-10** Windows 备份可以关闭、延迟、手动执行和重试，失败不影响手机功能。
- [ ] **AC-11** 无 HealthKit 样本、无热身记录、未知把数均能优雅展示。
- [ ] **AC-12** 原有 Swift 测试、手机数据层新增测试及 macOS Release IPA 构建通过。
- [ ] **AC-13** 双端真实设备验证回执、接力、误触恢复和离线编辑。
- [ ] **AC-14** Step 2 未引入无关视觉重写、长期分析或未经要求的服务器改造。

---

## 最终建议

明早人工审阅时，我建议优先关注三个决定：

1. **是否接受 SQLite3 与完整单场快照的组合。** 这是后续数据演进的基础。
2. **是否接受手机独占业务写入权。** 这是和当前架构差异最大、长期价值最高的产品决定。
3. **是否将超容量 Watch 文件回退随首轮交付。** 这是唯一明显扩大双端实施范围的通信改动，适合独立审核。

其余方案基本可以沿用现有工程能力，循序实现。

本轮工作树检查前后均保持干净。报告中的统计示例已核对，架构、接口及实施清单均为设计交付，尚未执行 Swift 编译、CI 或真机测试。正式 AOCI 认证和维护留给允许写入的实施阶段。

**这次重写最重要的成果，是让一场抱石训练在抵达 iPhone 的那一刻，就已经具备完整的保存、理解、修改和继续使用能力。**