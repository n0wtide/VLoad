# AGENTS.md — 项目协作宪章

## 定位与技术栈
- **项目**：纯自用抱石数据采集与负荷管理系统（当前：Phase 0 核心闭环已通过，进入 `Phase 1`；AC-4 待 2026-12-09 顺手验）。
- **技术栈**：采集端 `SwiftUI + HealthKit`（Watch + Companion iOS）；本机后端与看板 `TypeScript + Node.js + Hono + SQLite + Vitest`（Phase 1 启用）。

## 工程治理分工（不重复干活）
- **GitHub CI**：自动化构建未签名 IPA、运行单测/类型检查、校验索引新鲜度。
- **`/neat`（neat-freak）**：收尾对齐顶层文档（`README`/`AGENTS.md`/specs）、运行态与会话残留清场。
- **`AOCI`**（Phase 1 多模块后启用）：维护代码与数据库 Schema 机器索引；不在 `README.md` 手抄文件目录树。

## 4 条核心铁律
1. **先切片定界再动手**：开工前先写简短规格（做什么、不做啥、怎么验收），冒出的新想法一律丢进 `docs/BACKLOG.md`，严禁中途插队。
2. **规范 Git 纪律**：`main` 永远保持可构建/测试全绿；按 Conventional Commits（`feat/fix/docs/test/ci/chore`）小步原子提交；较大改动拉短分支，合并前亲自扫一遍 `git diff`；里程碑打 Tag。
3. **自动门禁 + 真机手测**：构建、单测与类型检查交给 CI 卡门；涉及手表交互、镁粉误触与 `HKWorkoutSession` 霸屏的改动必须真机实测通过。
4. **收尾跑 `/neat`，阶段写 3 句复盘**：每个切片/阶段收尾运行 `/neat` 对齐文档与清场；每完结一个 Phase 在 `docs/retro/` 写 3 句复盘（最顺的事 / 可避免的坑 / 下阶段微调一条规则）。

## Definition of Done (DoD)
- [ ] 对应切片规格中的验收标准（AC）全部达成（含真机实测或自动化测试证据）。
- [ ] 亲自检查 `git diff`，无调试残留、死代码或越界修改。
- [ ] 更新 `docs/STATUS.md`（及受影响规格/文档），按 Conventional Commits 提交。
