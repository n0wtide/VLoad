# STATUS — 现役状态与交接卡

- **更新日期**：2026-12-01
- **当前阶段**：Phase 0 — 最小真机权限探针（AC-1 已完成，等待小号冷却后推进真机安装与验收）

## 刚完成
- 正式定名 **`VLoad`** 并推送仓库至 `https://github.com/n0wtide/VLoad`。
- 修复 XcodeGen 覆写 `Info.plist`/entitlements 问题，GitHub Actions `macos-15` 编译全绿，已下载合法未签名包至 `D:\Pi\tools\WatchBridge\ipa\ClimbProbe-unsigned.ipa`（**AC-1 通过**）。
- 本机安装配置 `WatchBridge v0.1.8`（`D:\Pi\tools\WatchBridge\WatchBridge.exe`）与对照工具 `iloader v2.4.3`（`D:\Pi\tools\iloader-official\iloader-windows-x64.exe`），排查并实锤两个阻塞原因：
  1. `WatchBridge v0.1.8` 缺少 `iloader v2.4.3` 的最新 macOS 请求头覆盖补丁，直接登录易遇 `gsa.apple.com` 503；
  2. 新注册小号在 `iloader v2.4.3` 领 Xcode 令牌时报 `-22411`（老账号可过），需在 iPhone App Store 实机激活并冷却约 24 小时。

## 当前阻塞 / 待验证
- 等待新小号完成 App Store 实机激活并冷却 ~24 小时（主 Apple ID 不暴露给侧载工具）。
- 待小号在 `iloader v2.4.3` 确认可通过后，若 `WatchBridge` 尚未发新版，则为其补丁那 2 行登录请求头并本地编译后再验收 [AC-2 ~ AC-4](specs/phase0-probe.md)。

## 下次开工第一步
1. 打开 `D:\Pi\tools\iloader-official\iloader-windows-x64.exe`（v2.4.3），用冷却后的小号测试是否已解除 `-22411`。
2. 确认 Windows 服务 `Apple Mobile Device Service` 处于 `Running` 状态。
3. 通过更新版或补丁版 `WatchBridge` 签名安装 `D:\Pi\tools\WatchBridge\ipa\ClimbProbe-unsigned.ipa`，在 Apple Watch SE 上验收 AC-2 ~ AC-3（不干等 7 天，7 天后顺手验 AC-4）。
4. Phase 0 通过后按 [phase1-roadmap.md](specs/phase1-roadmap.md) 的 4 个垂直切片依次推进，优先尽早上墙攒真实数据。
