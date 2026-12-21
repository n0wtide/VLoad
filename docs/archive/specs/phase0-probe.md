# Phase 0 规格书：Apple Watch 真机权限与构建闭环探针

- **状态**：核心闭环通过（AC-1 ~ AC-3 真机全绿，AC-4 待 2026-12-09 顺手验收，可进入 Phase 1）
- **所属阶段**：Phase 0（技术风险排雷）

## 1. 目标（只做这一件事）
验证在 **Windows 主力开发 + GitHub Actions 云端编译 + 免费 Apple 账号（Personal Team） + Windows `WatchBridge` 签名安装** 链路下，能否在真实 Apple Watch SE 上稳定获得并长期续签以下两项核心权限：
1. 读取与写入 **HealthKit** 数据；
2. 启动 **`HKWorkoutSession`**（攀岩 `.climbing`）实现抬腕霸屏、息屏常亮，并在结束后把体能训练写回苹果「健康」。

## 2. 范围边界（Out of Scope）
本阶段**坚决不做**：
- 正式抱石双页交互、色块背景、热身粒子动画；
- Windows 本机 TypeScript 后端、SQLite 数据库与 Web 页面；
- `AOCI` 索引接入（待 Phase 1 多模块成型后启用）。

## 3. 验收标准（AC）
- [x] **AC-1（CI 构建合法性）**：GitHub Actions `macos-15` 成功产出 `ClimbProbe-unsigned.ipa`，包内 `Payload/ClimbProbe.app/Watch/ClimbProbeWatch.app` 结构完整、`WKCompanionAppBundleIdentifier` 等于 `com.ming9od.climbprobe`，且内外两层 `.app` 均包含 `com.apple.developer.healthkit` entitlement。（2026-12-01 已于 `n0wtide/VLoad` 跑绿并下载至 `D:\Pi\tools\WatchBridge\ipa\ClimbProbe-unsigned.ipa`，SHA-256 `849f25e4ecb10a31ef6d2e7c159a1e79cb47d5809adc4f01a15ecfa73b51b6f7`）
- [x] **AC-2（Windows 签名安装）**：在 Windows 使用 `WatchBridge` + 免费 Apple ID 成功签名并安装到配对 iPhone 与 Apple Watch SE，手表端图标出现且可正常冷启动。（2026-12-02 实测通过：双端开启开发者模式后，`WatchBridge` 签名安装并冷启动成功）
- [x] **AC-3（HealthKit + 霸屏核心闭环）**：
  - 点击「请求 HealthKit 授权」成功弹出系统权限页并完成授权；
  - 点击「读最近心率」能显示真实 BPM 与采样时间；
  - 点击「开始 30s 攀岩测试」后放下手腕再抬腕，屏幕**直接停留在 ClimbProbe 界面（不退回表盘/系统训练）**且计时器持续工作；30 秒结束（或手动结束）后，iPhone「健身 / 健康」App 内出现一条对应的攀岩体能训练记录。
  - （2026-12-02 实测通过：补丁版 `n0wtide/WatchBridge@feat/healthkit-capability` `6b0dc89` 开启 `HK421J6T7P` 后，免费小号授权弹窗、读取最近心率、实时心率及 30s 攀岩 `HKWorkoutSession` 抬腕霸屏均正常；iPhone「健身/健康」实测落盘 3 条各 30s 攀岩记录，每条含 6–7 次心率采样；备注手表 `finishWorkout` 回调报 `transaction block failed without an error` 但数据已完整写入，列入 Phase 1 结束时序加固）
- [ ] **AC-4（7 天覆盖重签存活）**：保留原始未改动的 `ClimbProbe-unsigned.ipa`（以及当前已安装数据），跨过首份描述文件 7 天到期时间后，在 `WatchBridge` 用同一 Apple ID 重新签名覆盖安装，仍能正常打开并继续读取心率与启动训练。（本次带 HealthKit 首次签名时间 2026-12-02 ~14:15，预计 2026-12-09 到期后复用原始 IPA + 补丁版 WatchBridge 顺手验证）

## 4. 关键技术选型说明
- 采用 **Watch App + Companion iOS App** 模板（而非 Watch-only），以满足 `WatchBridge` 解析 `Watch/*.app` 的包结构要求，并为 Phase 1 的 `WatchConnectivity` 离线队列同步铺路。
- 采用 **XcodeGen（`watch/project.yml`）** 声明式生成 `.xcodeproj`，避免在 Windows 上手写或维护易冲突的 Xcode XML/pbxproj 文件。

## 5. 失败预案（退路）
若真机实测确认免费 Apple ID + `WatchBridge` 重签会剥离 `HealthKit` entitlement 或阻止 `HKWorkoutSession` 霸屏：
1. 在 `docs/watch-app-findings.md` 补充真实报错截图/日志作为结论证据；
2. 决定是启用付费苹果开发者账号走正规开发签名，还是无痛切换至 **保底路线（iPhone 全屏 PWA + 原生体能训练 + `Health Auto Export` / 快捷指令同步至本机 TypeScript 后端）**。
