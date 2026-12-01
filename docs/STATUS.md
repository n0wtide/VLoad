# STATUS — 现役状态与交接卡

- **更新日期**：2026-12-01
- **当前阶段**：Phase 0 — 最小真机权限探针（仓库初始化与 CI 搭建完成，等待 GitHub 远端构建与真机验收）

## 刚完成
- 在 `D:\Pi\watch-app` 建立正式 Git 仓库，完成治理底座（`README.md`、`AGENTS.md`、`docs/BACKLOG.md`、`docs/specs/phase0-probe.md`），并迁入 `docs/watch-app-findings.md` 与 `docs/architecture-skeleton.md`（v0.4）。
- 搭建最小 `ClimbProbe`（iOS Companion + single-target watchOS App）探针工程（XcodeGen + SwiftUI + `HealthKit` + `HKWorkoutSession` 30 秒攀岩测试）。
- 配置 `.github/workflows/build-unsigned-ipa.yml`，在 `macos-15` 上无签名构建、校验 `Watch/*.app` 嵌套与 `WKCompanionAppBundleIdentifier`、注入 DER entitlements 并上传 `ClimbProbe-unsigned.ipa`。

## 当前阻塞 / 待验证
- 尚未推送至 GitHub 远端执行 CI 编译。
- 尚未在自己的 Apple Watch SE 上执行 [Phase 0 验收标准 AC-1 ~ AC-4](specs/phase0-probe.md)。

## 下一步行动
1. 在 GitHub 创建一个空仓库，关联 `origin` 并推送 `main` 分支。
2. 等待 Actions 工作流跑绿后，下载产物 `ClimbProbe-unsigned.ipa`（建议长期保存一份本地副本用于 7 天重签测试）。
3. 用 Windows `WatchBridge` 签名安装至 iPhone 与 Apple Watch SE，跑通 AC-1 ~ AC-3 后把实际结果回填进本文件及 `docs/specs/phase0-probe.md`。
