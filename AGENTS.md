# AGENTS.md — 项目协作宪章

## 定位与技术栈
- **项目**：纯自用抱石数据采集与负荷管理系统。现役版本与验收范围见 [项目状态](docs/STATUS.md)。
- **技术栈**：采集端 `SwiftUI + HealthKit + WatchConnectivity + CoreLocation`（Watch + Companion iOS）；本机后端与核对页 `TypeScript + Node.js 24 + Hono + node:sqlite + Zod + Vitest`（已启用）。

## 工程治理分工（不重复干活）
- **GitHub CI**：自动化构建未签名 IPA、运行单测/类型检查、校验索引新鲜度。提交后每 5 分钟查看一次运行状态。
- **`/neat`（neat-freak）**：按第 4 条开展交付收尾，核对顶层文档（`README`/`AGENTS.md`/specs）、运行态与会话残留。
- **`AOCI`**（`v0.1.1` 已启用）：维护代码与数据库 Schema 机器索引；不在 `README.md` 手抄文件目录树。

## 4 条核心铁律
1. **先切片定界再动手**：开工前先写简短规格（做什么、不做啥、怎么验收），冒出的新想法一律丢进 `docs/BACKLOG.md`，严禁中途插队。
2. **规范 Git 纪律**：`main` 永远保持可构建/测试全绿；按 Conventional Commits（`feat/fix/docs/test/ci/chore`）小步原子提交；较大改动拉短分支，合并前亲自扫一遍 `git diff`；里程碑打 Tag。
3. **自动门禁 + 真机手测**：构建、单测与类型检查交给 CI 卡门；涉及手表交互、镁粉误触与 `HKWorkoutSession` 霸屏的改动必须真机实测通过。
4. **交付收尾跑 `/neat`，Phase 结束写 3 句复盘**：仅在切片正式验收、发布归档或用户明确点名时运行 `/neat`。日常小改核对本次 `git diff` 和直接受影响的文档。同一次交付同时结束切片和 Phase 时，合并做一次收尾。每完结一个 Phase，在 `docs/retro/` 写 3 句复盘（最顺的事 / 可避免的坑 / 下阶段微调一条规则）。

## Definition of Done (DoD)
- [ ] 对应切片规格中的验收标准（AC）全部达成（含真机实测或自动化测试证据）。
- [ ] 亲自检查 `git diff`，无调试残留、死代码或越界修改。
- [ ] 更新 `docs/STATUS.md`（及受影响规格/文档），按 Conventional Commits 提交。

<!-- aoci:begin -->
## AOCI 仓库认知

AOCI 为本仓库维护一个稳定、可版本化、可增量更新的仓库级认知层，供模型跨任务复用对系统的理解。

`aoci.txt` 是面向模型的结构化认知索引。它以每个受管理文件、数据库表或其他受管理对象一条独立 Entry 的方式，用符号标签与 F/R/A/S 语义表达对象的核心职责、重要关系、对外契约，以及理解或修改系统时必须知道的非显然约束和设计决策。

Header、目录段和全部 Entry 共同组成完整仓库索引，可以覆盖前端、后端、配置、数据库结构及其他受管理内容。受管理内容发生变化时，通常只需维护受影响的认知条目，不需要重新生成整个索引。

AOCI 提供系统架构、对象职责、重要关系、对外契约和关键约束的高密度视图。

### 工作原理

AOCI 采用“模型生成、模型读取”的认知闭环。

Header、Entry 和 Curation 语义的创作只按当前机器签发的 Plan 与实时 Guide 执行；由 Host 模型基于当前绑定证据独立完成。

Entry 的语义必须来自模型对真实证据的理解。不得仅依据路径、文件名、扩展名、AST、符号列表、依赖扫描、正则、固定模板或规则引擎推导、预填、拼接或改写索引语义。

对 Fresh Bootstrap，只按当前机器签发的 Plan 和实时 Guide 执行。当它们要求创作时，Host 模型创作 Root、Meta、Tag 和 F/R/A/S，提供 authoring-run 声明，并把它绑定到 Plan、Evidence 与完整 Candidate。不得要求 AOCI 填写 `origin=host_model`、制造 Receipt 或把程序生成的 Framework 当作语义。本文件不自行重建 Onboarding 流程。内部批次不是用户决策；只有遇到既有批准边界或真实的安全、漂移、CAS、Recovery 条件才停止。

### 最小使用入口

- `aoci_rules`：取得当前AOCI版本的会话运行合同。
- `aoci_overview`：用 `check_only=true` 查看认知状态，或按任务需要读取指定范围或完整索引。
- `aoci_maintain`：受管理对象达到最终稳定状态后检查认知是否需要维护。
- `aoci_update_entry`：提交与当前证据和源码摘要绑定的完整语义更新批次。
- `aoci_report`：仅当当前布局和工具状态支持时，在证据不足、无法可靠生成语义时登记待办，不猜写。

其他MCP工具、CLI命令、参数和专项流程，以当前工具说明、Guide和 `--help` 返回内容为准，不在本文件中重复完整手册。

本区块只规定仓库接入、认知使用和收尾原则。下节规定本仓库何时请求认知正文，优先于 `aoci_rules` 中通用的会话预读和压缩重载安排。`aoci_rules` 承载当前会话合同，Guide实时输出承载当前Plan的执行顺序与停点，工具Schema、Spec和Validator承载机器结构与判据；Prompt、Description、README和静态文档不能覆盖这些机器事实。

### 建立、生成和恢复认知

1. 新会话或 Agent Run 从当前任务需要的证据开始。范围明确的问答、文档修改、局部排查或实现可直接使用相关源码、测试和规格，按需查询 AOCI 的指定范围或条目。仅会话开始不触发 AOCI 预读。需要使用 AOCI 且当前会话合同不可用时，调用一次 `aoci_rules`。

   已有与当前仓库根、索引版本、AOCI 服务和所需范围匹配的可靠认知时，直接复用。只有当前任务确实依赖全局架构、跨模块契约或仓库级影响判断，且现有可靠认知及局部证据不足时，才按需请求完整 Whole-Index。用户明确要求全量读取时，执行完整交付流程。

2. 从已知 Host 上下文压缩恢复时（包括宿主注入的压缩摘要），此前的完整认知视为不可靠。压缩 handoff 只保留安全续接所需的 receipt 身份、未完成 write 或 Recovery 状态、当前任务断点及检查点续接信息。正式 Whole-Index、Overview Header、Entry、Chunk、Challenge 和 Attestation 正文均不得复制或摘要进 handoff。

   对每次已知压缩，先用新的 `refresh_event_id` 调用 `aoci_overview(check_only=true, refresh_reasons=["context_compaction"])` 一次，读取紧凑的认知与治理状态。该检查不恢复完整认知，也不触发分块读取或 Attestation。局部证据足够时，直接继续基于证据的任务。仅在符合第 1 条的全量读取条件时，才用同一 `refresh_event_id` 请求普通完整 Overview。已知发生压缩时不得使用认知 probe 恢复认知。

   `context_compaction`、项目 `cognition_refresh_threshold` 下的机器 `semantic_threshold` 和主要 `phase_transition` 都可通过 `check_only=true` 获取 checkpoint 状态。刷新建议用于判断下一步，是否读取正文由当前任务的证据需求决定。实际执行写入或维护时，仍须遵守已报告的 Dirty、Stale、Recovery 和其他治理状态。

   Agent显式调用普通 `aoci_overview`（未设置 `check_only` 或为false）时，只要能形成一致的CognitionSet，AOCI必须完整交付请求scope。不得因为已有receipt、阈值未达到或没有待处理刷新原因而抑制正文。正式认知Dirty或Stale时仍交付正文，但必须标记不可靠。存在未决恢复或无法形成一致snapshot时失败关闭，不返回混合正文。

   普通Overview返回 `continuation_required=true` 时，必须原样提交 `next_cursor` 并自动继续到 `completed=true`。不得询问用户、开始业务任务或给出阶段性系统结论。Host截断、缺块、重复、乱序、cursor失败、Index变化或`chunk_tokens`变化时停止本次认知链。Attestation完成前不得用Memory、源码、Spec、`aoci.txt`、历史会话、scope、search或Entry读取修补或补充Whole-Index认知。Challenge ordinal是正式Entry序列中的1-based位置；Header内容、注释、空行、Section/Overview/Chunk Marker、Receipt与Metadata均不计数，Chunk Receipt ordinal使用同一序列。Attestation必须原样回绑本次Challenge发布的当前`index_sha256`、`entry_sequence_sha256`与`entry_count`；旧Index、旧Entry序列、旧数量或旧Attestation均无效。完整链结束后只正式提交一次既有模型认知Attestation；同一响应只允许一次不改变语义答案的JSON Schema或字段格式修正。对象、Tag或F不匹配即失败且认知吸收不确定，不得语义重试或旁路补答。首次认知失败时还不得执行Root/Meta、Migration、全局布局或其他未重新绑定的系统级决策。上下文压缩刷新若传输完整、认知身份不变、治理对齐且没有Recovery或第三方冲突，即使Attestation为partial或fail也消耗该refresh generation，并继续原任务，不再自动重读Overview。`system_mastery_percent`只自评系统框架——架构、职责、强关系、稳定外部契约以及高熵安全和维护约束——不表示完整实现或运行实况知识；机器索引覆盖率必须分开。默认只向用户输出由本次真实覆盖率、Challenge、块数、Token和掌握度生成的规定成功或失败一句话。Host截断时提示用户把 `overview_delivery.chunk_tokens` 设置为更小的合法值后重新开始，不得自动修改。

   加法认知等级必须与严格证明字段分开解释。`delivery_verified`表示已加载Index且Host交付已确认，但完整认知验证仍未完成；应表达为“已加载且交付已验证”，不得描述为“没有认知”或“没有理解系统”。`cognition_verified`要求Attestation通过（Challenge至少80%的ordinal完全正确且对象身份至多失手一处），`cognition_governed`还要求治理对齐。通用完整读取失败句只用于真实交付故障。

   当Overview响应包含可选`cognition-state/v2`投影时，必须分别解释各维度。其Level止于`model_cognition_usable`；`strict_attestation_verified`、`governance_aligned`与`current_system_cognition_reliable`都是独立状态，绝不参与该Level。ordinal、对象身份、Tag或核心F不匹配可以导致严格Attestation失败，而模型认知仍然可用；不得仅凭这种不匹配就宣称模型没有理解系统。只有`current_system_cognition_reliable=true`允许无保留地声称当前完整系统认知可靠。投影缺失时继续使用上述Legacy解释。

   普通的只读审计、分析、检查、不修改代码或不提交、不push，不自动等于严格零写入，也不改变上述认知有效性判断。Codex Memory和历史Skill只能辅助恢复经验、用户偏好与调查方向，不能替代与当前仓库根、索引摘要、AOCI服务身份和认知范围匹配的当前认知收据；项目AGENTS和当前AOCI身份在AOCI状态上优先于历史Memory。

   只有用户明确禁止Ledger、元数据、`.aoci`运行资产及任何文件写入时，才按严格零写入处理。若必要的认知建立与该边界冲突，必须报告冲突并请求用户裁决或建议使用隔离副本，不得静默以Memory替代当前仓库认知。

3. 仓库没有可用的完整索引，或当前只有最小骨架、Header不完整、Entries未完成、必要Curation尚未裁决时，如果需要建立正式完整AOCI索引，先取得 `aoci_rules`，然后进入当前AOCI Guide。由Guide依据仓库真实状态决定下一阶段并完成必要安全步骤。

   `aoci_maintain` 不替代索引建立流程。

   不在本文件中自行重建或硬编码完整索引生成状态机。

4. 在长程任务中，模型负责保留当前认知收据并正确使用刷新门禁：

   - Host 报告上下文压缩时，按第 2 条先做一次 `context_compaction` 检查点；AOCI 不能自行推断 Host 事件；
   - 进入真正的主要阶段时声明 `phase_transition`，不得把函数、测试运行或小步骤当作阶段；
   - 在有用的稳定检查点通过 `check_only=true` 取得机器语义计数；
   - 按第 1 条结合当前任务和已有证据，决定是否读取指定范围或完整 Overview；
   - 在维护和对齐完成前，保留AOCI报告的Dirty或Stale可靠性状态。

### 任务收尾与认知维护

5. 纯只读问答、分析、版本核验，或没有产生受AOCI管理对象变化的任务，不需要调用维护工具。当前AOCI版本是任意`aoci_overview` check_only或`aoci_maintain`响应里的`cognition_receipt.mcp_service_version`；二进制路径是项目`.mcp.json`里的`command`，CLI不必在PATH上。

6. 发生受AOCI管理对象变化时，待其达到本次任务的最终稳定状态后，只调用一次 `aoci_maintain`。不要在每次中间修改后逐文件维护。

7. 若维护结果返回真实语义候选，Host 模型必须基于每个候选绑定的对象和必要证据，独立创作完整标签与F/R/A/S更新。通过 `aoci_update_entry` 一次提交当前机器签发批次的完整候选集合，同时原样保留每项 `source_sha256`、`candidate_id` 与对应domain批次身份。`max_entries`只限制单次请求和原子事务，不限制logical plan、Whole-Index或Managed Scope。`remaining`非零时，在当前批次成功Apply后重新调用Maintain并从新preimage继续；绝不能为满足transport上限缩减Index覆盖或自行截取返回批次。

   没有足够证据且当前布局支持 `aoci_report` 时，使用它而不猜测、套用模板或为消除待办而生成缺乏证据的认知。

8. 必须遵守工具返回的结构化状态和安全边界：

   - `repair_required`：只修复明确命中的候选，再重新提交当前机器签发的完整批次；
   - `stopped`：结束当前写入尝试并检查 `failed_step`、错误、正式写入证据与Recovery。auto模式下，已证明零写入则记录closure并重新Plan；完整Intent和可证明postimage则Resume；策略要求Rollback且preimage可证明则精确恢复后重新Plan。只有证据不足、第三方正式字节冲突、需要审批或外部动作，或命中其他真实安全边界时，才停止整个用户任务；
   - 冲突、审批、人工裁决、权限和安全信号不得忽略；
   - 已经对齐后不得重复维护或重复写入；`refresh_ready_for_overview` 是checkpoint事实，由Agent决定是否为下一阶段请求普通完整Overview。

   维护完成后如果又修改了任何受管理对象，之前的维护结果失效，应在新的最终稳定状态重新完成收尾。

9. 用户只限制业务文件范围，但没有明确禁止仓库托管资产时，AOCI托管资产可以在收尾阶段为保持认知一致而更新，并应在审计和提交中与业务文件区分。

   用户明确禁止修改 `aoci.txt`、`.aoci`、元数据或任何额外文件时，以用户限制为准，不得写入，并如实报告剩余不一致。

### 专项流程

初始化、完整索引生成、Header生成、Entries生成、数据库结构索引、Curation、人工评审和故障恢复，只按当前AOCI Guide或工具在对应阶段返回的指令、命令和安全停点执行。

不预加载、不猜测，也不自行重建这些专项流程。平台调用方式、请求格式、批次上限、审批规则、索引格式细节和恢复步骤由对应Guide、工具说明、模型Prompt和CLI帮助按需提供。
<!-- aoci:end -->
