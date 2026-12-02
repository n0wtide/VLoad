# STATUS — 现役状态与交接卡

- **更新日期**：2026-12-02
- **当前阶段**：Phase 0 核心闭环已通过（AC-1 ~ AC-3 真机全绿，AC-4 待 2026-12-09 顺手验）→ 准备启动 Phase 1

## 刚完成
- 免费小号解除 `-22411` 并成功登录，验证双端开启开发者模式后 `WatchBridge` 可正常冷启动（**AC-2 通过**）。
- 定位 `WatchBridge v0.1.8` 剥离 `com.apple.developer.healthkit` 的根因，在个人 Fork `n0wtide/WatchBridge@feat/healthkit-capability`（`6b0dc89`）移植 `HK421J6T7P` capability 补丁并经 GitHub Actions `windows-latest` 云端编出补丁版 `WatchBridge.exe`。
- 用补丁版 `WatchBridge.exe` 重签安装同一份 `D:\Pi\tools\WatchBridge\ipa\ClimbProbe-unsigned.ipa`，在 Apple Watch SE 真机跑通 HealthKit 授权、读取最近心率、实时心率、30s `.climbing` `HKWorkoutSession` 抬腕霸屏，并在 iPhone「健身/健康」核对到 3 条各 30s 攀岩记录（每条 6–7 次心率采样，**AC-3 通过**），实锤 **$0/年免费账号 + Windows 侧载方案完全可行**。
- 完成 Phase 0 三句复盘（[docs/retro/phase0.md](retro/phase0.md)）。

## 遗留非阻塞项
- **AC-4（7 天覆盖重签）**：本次带 HealthKit 首次签名时间 `2026-12-02 ~14:15`，保留原始 `D:\Pi\tools\WatchBridge\ipa\ClimbProbe-unsigned.ipa` 与补丁版 `WatchBridge.exe`，待 `2026-12-09` 到期后顺手重签覆盖验证。
- **训练结束时序加固**：探针 `finishWorkout` 回调曾报 `transaction block failed without an error`（尽管数据已完整写入健康库），已登记至 [BACKLOG.md](BACKLOG.md)，在 Phase 1 正式版改为 `stopActivity` → `endCollection` → `finishWorkout` → `end` 并防重入。

## 下次开工第一步
1. 按 [phase1-roadmap.md](specs/phase1-roadmap.md) 启动 Phase 1 垂直切片（若需对齐新的 Phase 1 文档改动，可先运行 `/neat`）。
2. `2026-12-09` 证书到期时，用补丁版 `WatchBridge.exe` + 同一份 `ClimbProbe-unsigned.ipa` 顺手完成 AC-4 验收。
