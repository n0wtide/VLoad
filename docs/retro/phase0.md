# Phase 0 复盘（真机权限探针）

- **最顺的事**：用 GitHub Actions `macos-15` 编译未签名包以及在个人 Fork 上云端编出带 `HK421J6T7P` 补丁的 `WatchBridge.exe`，全程免装本机 Xcode 与 Rust 环境并一举实锤免费个人账号可开通 HealthKit 与 `HKWorkoutSession` 霸屏。
- **可避免的坑**：一开始没对照检查小号在设备的条款/冷却激活、双端独立开发者模式弹窗以及 `WatchBridge v0.1.8` 未开启 `HK421J6T7P` 的差异，来回排查多花了一天。
- **下阶段微调一条规则**：遇到苹果签名/权限与工具链路边界问题时，先看构建产物与签名工具对 `entitlements` / 服务端 capability 的真实处理源码，再用真机单步日志验证。

> 备忘：2026-12-09（首签满 7 天后）用同一份原始 `ClimbProbe-unsigned.ipa` + 补丁版 `WatchBridge.exe` 顺手完成 AC-4 覆盖重签核验。
