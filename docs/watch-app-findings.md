# Apple Watch 自用 App 探路记录

调研日期：2026-12-01

## 目标与结论

以 Windows 为主力开发机，做一个装在自己 Apple Watch SE 上的 App，由手表端读取 HealthKit 数据。理想状态是使用免费 Apple 账号，装好后自动续签，长期自用。

- **开发可行。** Windows 可以写 Swift/SwiftUI 代码和测试纯 Swift 逻辑。首次编译 watchOS 安装包使用 Mac 上的 Xcode，借用或远程使用 Mac 均可。
- **免费签名 7 天与电脑无关。** Xcode 的免费 Personal Team 描述文件从签发起有效 7 天。全程在 Mac 上开发也有这个限制。描述文件到期后，已安装的构建无法启动，通常可重新签名并安装同一版本。
- **免费账号 + 手表端 HealthKit 真机已打通，自动续签仍缺失。** 2026-12-02 已在 Apple Watch SE 实测确认：免费 Apple ID（Personal Team）配合补丁版 `WatchBridge`（开启 `HK421J6T7P`）可稳定完成安装、HealthKit 读写与 `HKWorkoutSession` 霸屏；目前仅剩 7 天到期后的手动覆盖重签（AC-4，预计 2026-12-09 核验）待跑，手表端全自动后台续签尚无现成工具支持。

资料：[Apple Xcode 系统要求](https://developer.apple.com/xcode/system-requirements/) · [Apple 免费开发账号规则](https://developer.apple.com/help/account/basics/about-your-developer-account/) · [Swift on Windows](https://www.swift.org/install/windows/)

## 打包方式

Apple 的 **Watch-only App** 只包含手表 App。**Watch App with New Companion iOS App** 同时创建手表端和 iPhone 宿主。已经配对的 iPhone 满足设备前提。如要用 WatchBridge 或 iLoader 的相关分支，从一开始就选第二种模板，导出包含 iPhone 宿主与 `Watch/*.app` 的 IPA。iPhone 宿主做一页即可，核心功能和 HealthKit 放在手表端。

资料：[Apple watchOS 项目设置](https://developer.apple.com/documentation/watchos-apps/setting-up-a-watchos-project/) · [WatchBridge 中文说明](https://github.com/AdminZachary/WatchBridge/blob/main/README.zh-CN.md)

## 工具调查

| 方案 | 已核实的能力 | 对本项目的限制 |
| --- | --- | --- |
| **WatchBridge v0.1.8** | 作者在 Windows 上验证过手表配套 App 的签名、安装和启动。支持 USB，配置后可走 Wi-Fi / Network。 | 发布版的自动续签只收 iPhone-only IPA，主动拒绝含 Watch App 的包。HealthKit 需要单独验证。 [续签文档](https://github.com/AdminZachary/WatchBridge/blob/main/docs/automatic-renewal.md) · [发布版源码](https://github.com/AdminZachary/WatchBridge/blob/e6663aeddb1ae9c5f4c2c67ce43f9a4cc9e2ed2b/src-tauri/src/renewal/management.rs#L803-L820) · [测试说明](https://github.com/AdminZachary/WatchBridge/blob/main/docs/WATCHBRIDGE_TESTING.md) |
| **Rzbck 的 iLoader / isideload 分支** | 作者在 Windows 上验证过 iPhone 宿主和 Apple Watch 配套 App 的安装、启动，测试 App 走过 HealthKit capability 配置。 | 未公开明确使用哪类账号，也未找到手表自动续签及续签后读 HealthKit 的真机记录。上游 PR 将 HealthKit 处理排除在范围外。 [真机验证记录](https://github.com/Rzbck/iloader-watch-companion/blob/main/docs/COMPATIBILITY.md) · [上游 PR](https://github.com/nab138/isideload/pull/12) |
| **AndreySemjonov 的 iLoader 分支** | Windows 可手动安装配套手表 App。 | 自动续签仅覆盖 iPhone App。未找到手表 HealthKit 验证。 [仓库](https://github.com/AndreySemjonov/iloader) · [续签文档](https://github.com/AndreySemjonov/iloader/blob/main/docs/automatic-renewal.md) |
| **Sideloadly** | 官网 v0.71.0 更新记录确认付费开发者账号能处理 Apple Watch App 签名。 | 未确认免费账号可对手表端自动续签并保留 HealthKit。 [更新记录](https://sideloadly.io/changelog) |
| **AltStore / SideStore** | iPhone 侧载和刷新有文档。 | 未找到手表端同时满足安装、自动续签和 HealthKit 的验证。 [AltStore 手表重签讨论](https://github.com/altstoreio/AltStore/issues/229) · [SideStore FAQ](https://docs.sidestore.io/docs/faq.html) |

## Windows 手动续签流程

以下流程以首次也通过 WatchBridge 安装为前提，避免切换签名工具或开发团队时改变 App 标识。

1. 首次用 USB 连接配对的 iPhone，按 WatchBridge 指引准备 Apple Watch 的开发者模式。长期保留同一份**原始 IPA**。
2. 手动续签时，在 Windows 打开 WatchBridge，选择 iPhone 的 USB 连接，或者已配置好的 **Network** 连接。让 iPhone 与手表保持解锁、靠近。
3. 用首次安装时的 Apple ID，在「安装 Watch App」选中同一个原始 IPA，再点「签名并安装」。保留旧 App，先尝试覆盖安装。复用 IPA 时无须重新编译。
4. 装完在手表上实际读一条 HealthKit 心率记录，记录安装时间。跨过**上一份**描述文件的到期时间后，再打开 App 并重新读取。拿到新描述文件才能开始新的 7 天周期。

资料：[WatchBridge 安装入口](https://github.com/AdminZachary/WatchBridge/blob/v0.1.8/src/App.tsx#L119-L128) · [Apple Personal Team 有效期](https://developer.apple.com/help/account/basics/about-your-developer-account/)

## 最小真机验证

优先做一个只有「读最近一条心率」按钮的 Watch App。用免费账号在手表端申请心率读取授权，显示样本的 BPM 与时间戳。依次确认首次安装能读、手动重签并覆盖后能读、旧有效期过去后还能读。这样可以区分签名是否续上、App 是否能启动、HealthKit 是否真的授权可用。2026-12-02 已用补丁版 `WatchBridge` 完成第 1 步（首次安装授权、读心率与 30s 攀岩写入全绿）；第 2–3 步（7 天到期覆盖重签，AC-4）待 2026-12-09 顺手执行。

若愿意付费且想减少维护，Apple Developer Program 配合 Xcode 开发签名或 Ad Hoc 可安装到登记过的设备。此路线无需公开上架，避开免费账号的七天周期，描述文件仍有自己的到期日。

资料：[Apple HealthKit 授权](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data) · [Apple Ad Hoc 描述文件](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/)

## 2026-12-01 真机探路实测补充

1. **WatchBridge v0.1.8 登录 503 根因**：`WatchBridge v0.1.8`（2026-11-24）尚未合入上游 `nab138/iloader v2.4.3`（2026-11-29）的登录请求头覆盖补丁（`client_info: <MacBookPro17,1> <Mac OS X;27.2.1;26B131> <com.apple.AuthKit/1 (com.apple.akd/1.0)>` 与 `user_agent: akd/1.0 CFNetwork/3896.200.61 Darwin/27.2.0`），直接登录易触发 `gsa.apple.com` HTTP 503（对应 WatchBridge Issue #18）。
2. **新注册小号令牌被拒（`-22411`）**：全新网页注册的免费 Apple ID 在 `iloader v2.4.3` 申请 Xcode 开发者令牌时返回 `-22411`（同一客户端下老账号可正常通过）。需先在 iPhone App Store 实机登录一次激活并冷却 24 小时后再试；主力 Apple ID 出于安全考虑不用于第三方侧载工具。

## 2026-12-02 真机闭环突破实测

1. **原版 `WatchBridge v0.1.8` 剥离 HealthKit 根因**：原版 `vendor/isideload` 仅请求 `APG3427HIY`（App Groups），未向苹果请求 `HK421J6T7P`（HealthKit capability），重签时直接使用描述文件 entitlements 覆盖签名，导致手表运行时报 `missing com.apple.developer.healthkit entitlement`。
2. **补丁验证**：在 `https://github.com/n0wtide/WatchBridge`（分支 `feat/healthkit-capability`，commit `6b0dc89`）移植 `Rzbck/isideload` 的 HealthKit capability 补丁（依据 `NSHealthShareUsageDescription` / `NSHealthUpdateUsageDescription` 为对应 App ID 启用 `HK421J6T7P`），经 GitHub Actions `windows-latest` 云端编出补丁版 `WatchBridge.exe`。
3. **实锤结论（$0/年可行）**：免费 Apple ID（Personal Team）在苹果服务端可正常签发 `HK421J6T7P` / `com.apple.developer.healthkit`；Apple Watch SE 真机通过 HealthKit 授权、最近心率读取、训练中实时心率、30s `.climbing` `HKWorkoutSession` 抬腕霸屏，并在 iPhone「健身/健康」实测落盘 3 条各 30s 攀岩记录（每条含 6–7 次心率采样）。
4. **已知细节**：手表端 `finishWorkout` 回调曾报 `transaction block failed without an error` 但健康库已实际保存成功；Phase 1 正式版需将结束时序改为 watchOS 10+ 规范的 `stopActivity(with:)` → `endCollection(at:)` → `finishWorkout()` → `end()` 并做好防重入。
5. **开发者模式备忘**：iPhone 与 Apple Watch 本机的「设置 → 隐私与安全性 → 开发者模式」相互独立，均须完整走完「打开 → 重启 → 解锁后弹窗点打开并输密码」。
