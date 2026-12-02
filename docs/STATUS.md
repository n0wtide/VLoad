# STATUS — 现役状态与交接卡

- **更新日期**：2026-12-02
- **当前阶段**：Phase 1 Slice 2 已实现，待 GitHub CI 与 Apple Watch SE / iPhone 真机验收。

## Slice 2 本地实现

- [Slice 2 规格](specs/phase1-slice2-sync.md)覆盖 Watch / iPhone 单次定位、围栏认馆、手动选馆与新增岩馆。双端和后端共享深圳、珠海 18 家门店种子，普岚和方程式使用待照片校准的色标。
- Watch 空闲回前台、训练结束或自动匹配满 60 秒失效时重新定位，手动选馆只作用于下一场。超过 60 秒或误差大于 150 米的定位结果不参与开始训练时的自动认馆、填坐标或校准。
- Watch 即时保存攀爬草稿，启动时尝试恢复 HealthKit 训练。仅在会话进入 `.stopped` 后保存苹果健康；4 秒未停止时直接用已缓存的心率和活动能量封存本地场次。iPhone 持久保存场次和自定义岩馆后回执，Windows 恢复旧数据库时可补建缺失岩馆，再重试坐标校准或用原 UUID 重推场次。
- Windows 服务启动时显示局域网 IPv4 地址，核对页显示 WGS-84 坐标。UPPER 宝安与龙华围栏分别为 300 米和 400 米，迁移只升级旧默认半径。坐标均为空时回填坐标并保留自定义半径。
- 本地服务器验证通过 `npm --prefix server run typecheck`、`npm --prefix server test`（2 个测试文件，9 项通过）。索引门禁使用 `D:\Pi\tools\aoci\aoci.exe --repo D:\Pi\watch-app check --quiet`。

## 发布与真机验收

1. **AC-1**：核验 GitHub Actions 的 macOS Release 双端构建和未签名 IPA，以及 Linux 上的 Server & AOCI CI。
2. **AC-2 与 AC-3**：签装到 Apple Watch SE 与 iPhone，核验约 1 分钟训练、腕上行为、强退后的训练恢复、苹果健康原始指标、未匹配入口与单次定位重试，以及换地点后重新认馆和坐标校准。
3. **AC-4**：关闭 Windows 服务，在 Watch 记录两条攀爬，结束后确认 iPhone 队列收到场次，杀后台重开核验落盘。恢复服务后在 `http://127.0.0.1:8787/` 查看两条明细，用 iPhone「重推幂等验证」核对 SQLite 行数。
4. **AC-5**：后端种子一致性测试已通过。发布时核对 CI 的索引门禁。

## 既往验收

- [Slice 1](specs/phase1-slice1-server.md) 的 AC-1 至 AC-5 已通过本地验收，覆盖 SQLite 迁移、场次幂等同步、馆级色标、浏览器核对页和 CI 配置。
- Phase 0 AC-1 至 AC-3 已通过真机验证。Phase 0 AC-4 待 `2026-12-09` 首签描述文件到期后，使用同一原始 `D:\Pi\tools\WatchBridge\ipa\ClimbProbe-unsigned.ipa` 与补丁版 `WatchBridge.exe` 验证覆盖重签。参见 [Phase 0 复盘](retro/phase0.md)。
