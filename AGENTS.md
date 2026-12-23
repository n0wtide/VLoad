# AGENTS.md — 项目协作宪章

## 定位与技术栈
- **项目**：纯自用抱石数据采集与负荷管理系统。按[开发路线图](docs/ROADMAP.md)确定工作顺序和原因，按[项目状态](docs/STATUS.md)核对已交付范围与下一张任务卡。`docs/archive/` 只供追溯，旧阶段计划、工具要求和分支指令均已停用。
- **技术栈**：采集端 `SwiftUI + HealthKit + WatchConnectivity + CoreLocation`（Watch + Companion iOS）；本机后端与核对页 `TypeScript + Node.js 24 + Hono + node:sqlite + Zod + Vitest`（已启用）。

## 工程治理分工（不重复干活）
- **GitHub CI**：自动化构建未签名 IPA、运行单测/类型检查。触发 CI 后每 150 秒查看一次运行状态，结束即停。
- **`/neat`（neat-freak）**：按第 4 条开展交付收尾，核对顶层文档（`README`/`AGENTS.md`/specs）、运行态与会话残留。
- **项目导航**：需要跨模块定位时运行 `node tools/project.mjs view`。已知文件直接读源码。地图是本地派生产物，不手写、不提交、不要求每次会话读取。

## 4 条核心铁律
1. **先切片定界再动手**：开工前先写简短规格（做什么、不做啥、怎么验收），冒出的新想法登记在 Backlog.md 看板（见 `docs/BACKLOG.md`），严禁中途插队。
2. **规范 Git 纪律**：`main` 永远保持可构建/测试全绿；按 Conventional Commits（`feat/fix/docs/test/ci/chore`）小步原子提交；较大改动拉短分支，合并前亲自扫一遍 `git diff`；里程碑打 Tag。
3. **自动门禁 + 真机手测**：构建、单测与类型检查交给 CI 卡门；涉及手表交互、镁粉误触与 `HKWorkoutSession` 霸屏的改动必须真机实测通过。
4. **交付收尾跑 `/neat`，Phase 结束写 3 句复盘**：仅在切片正式验收、发布归档或用户明确点名时运行 `/neat`。日常小改核对本次 `git diff` 和直接受影响的文档。同一次交付同时结束切片和 Phase 时，合并做一次收尾。每完结一个 Phase，在 `docs/retro/` 写 3 句复盘（最顺的事 / 可避免的坑 / 下阶段微调一条规则）。

## Definition of Done (DoD)
- [ ] 对应切片规格中的验收标准（AC）全部达成（含真机实测或自动化测试证据）。
- [ ] 亲自检查 `git diff`，无调试残留、死代码或越界修改。
- [ ] 更新 `docs/STATUS.md`（及受影响规格/文档），按 Conventional Commits 提交。

重要的跨端职责、数据归属和设计取舍变化时更新 [架构说明](docs/ARCHITECTURE.md)。单个实现调整无需另写摘要。

任务保存在 `backlog/tasks/`。运行 `node tools/project.mjs tasks` 查看，新增或更新用 `node tools/project.mjs tasks task <create|edit> ...`。只在涉及任务时使用。架构变更若触及两条跨设备连接，同步检查 `tools/project.mjs` 的 links。

<!-- BACKLOG.MD GUIDELINES START -->
<!-- backlog.md-instructions-version: 2.0.0 -->
<h2>Backlog.md</h2>
<p>This project uses Backlog.md for tasks (plans, acceptance criteria, Q&amp;A), drafts, milestones, docs and project decisions.</p>
<ul>
<li><code>backlog agent-instructions</code> — Start here for Backlog work.</li>
<li><code>backlog &lt;command&gt; --help</code> — Commands and options (record changes via CLI only).</li>
</ul>
<!-- BACKLOG.MD GUIDELINES END -->
