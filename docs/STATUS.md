# STATUS — 现役状态与交接卡

- **更新日期**：2026-12-02
- **当前阶段**：Phase 1 Slice 1 已完成（AC-1 ~ AC-5 本地全绿，待提交推送验证远端 CI）→ 准备进入 Slice 2

## 刚完成
- 按 [phase1-slice1-server.md](specs/phase1-slice1-server.md) 完成 `server/` 本机后端搭建：`TypeScript + Node.js 24 + Hono + node:sqlite + Zod + Vitest`、`0001_init.sql` 4 张核心表迁移、`POST /api/sync/session` 单事务幂等同步、`GET /` 最简浏览器核对页与 `scripts/sim-sync.ts` 模拟脚本。
- 按单店粒度（`brand` + `branch_name` + 独立坐标 + 独立 `hardness_offset`）预置 3 套确认色标模板：`岩浪`（8 色 V0–V7+）、`Upper`（10 色）、`香蕉攀岩`（8 色 0–20 自有数字体系，非 V 级）。
- 本地验证全绿：`tsc --noEmit` 0 错误、`vitest run` 6/6 全绿、实机 `npm run sim:sync` 幂等去重 + 原地 sRPE/撤销更新 + `GET /` 200 OK 通过。
- 升级 GitHub Actions：新增 `.github/workflows/server-ci.yml`（`ubuntu-latest` 跑 `tsc` + `Vitest` + `aoci check`），并为 `.github/workflows/build-unsigned-ipa.yml` 增加 `watch/**` 路径过滤。
- 安装 `aoci-spec/aoci-code` `v0.1.1` 至 `D:\Pi\tools\aoci\aoci.exe`，完成 `init` + `scan` 与 38 条代码认知条目写入（`aoci verify --json` 与 `aoci check --json` 均返回 0，`governance_aligned: true`）。
- （Phase 0 历史记录）：免费小号解除 `-22411` 并于 Apple Watch SE 真机通过 AC-1 ~ AC-3，三句复盘见 [docs/retro/phase0.md](retro/phase0.md)。

## 遗留非阻塞项
- **AC-4（7 天覆盖重签）**：本次带 HealthKit 首次签名时间 `2026-12-02 ~14:15`，保留原始 `D:\Pi\tools\WatchBridge\ipa\ClimbProbe-unsigned.ipa` 与补丁版 `WatchBridge.exe`，待 `2026-12-09` 到期后顺手重签覆盖验证。
- **训练结束时序加固**：探针 `finishWorkout` 回调曾报 `transaction block failed without an error`（尽管数据已完整写入健康库），已登记至 [BACKLOG.md](BACKLOG.md)，在 Phase 1 Slice 2 正式版改为 `stopActivity` → `endCollection` → `finishWorkout` → `end` 并防重入。

## 下次开工第一步
1. 审核 Slice 1 `git diff` 并提交推送至 GitHub，确认 `Server & AOCI CI` 在 `ubuntu-latest` 全绿。
2. 按 [phase1-roadmap.md](specs/phase1-roadmap.md) 启动 **Slice 2**（自动认馆 + `WatchConnectivity` + iPhone 持久化队列 → Windows 同步，顺手加固 `HKWorkoutSession` 结束时序）。
3. `2026-12-09` 证书到期时，用补丁版 `WatchBridge.exe` + 同一份 `ClimbProbe-unsigned.ipa` 顺手完成 Phase 0 AC-4 验收。
