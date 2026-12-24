# VLoad · 个人抱石训练档案

Apple Watch 在岩壁旁记录尝试，iPhone 保存训练、复盘和待续线路。Windows 可选备份，默认关闭。[远端仓库](https://github.com/n0wtide/VLoad)沿用探针时期的包名 `ClimbProbe`。

## 现在先做什么

**[路线图](docs/ROADMAP.md)的 02 训练复盘正在真机验证。** 续做请先看[当前分支、待签装包和验收进度](docs/STATUS.md)。iPhone 训练页可直接复盘最近一场、补评分，其他场次按月排列。点进单场可看表现、时间轴和体能。手表还没同步时，从训练页点「写手记」，收到记录后在手记顶部点「关联训练」。

截至 2026-12-21，已有记录全部来自测试。现在可以验证记录和统计方法。要判断自己是否进步，还需要积累真实训练。

iPhone 外观默认跟随系统，点「我的」右上角半圆图标可固定浅色或深色。订阅、语速和自动朗读在「我的 → 复盘与订阅」。在线整理默认关闭，使用前按[真机检查表](docs/plans/02-device.md)核对登录、用量和通知。

## 开工入口

日常打开 `D:\Pi\watch-app`。继续 02 请沿用[项目状态](docs/STATUS.md)所列分支。独立新任务从本地 `main` 开短分支。首次使用运行 `.\tools\setup-project.ps1`。

| 想知道什么 | 去哪里看 |
| --- | --- |
| 接下来做什么，为什么这样排 | [开发路线图](docs/ROADMAP.md) · [02 训练复盘](docs/plans/02-recap.md) · [03 同馆成长与训练投入](docs/plans/03-trends.md) |
| 待签装包、真机证据和主线差异 | [项目状态](docs/STATUS.md) |
| 数据存在哪里，纠错和补传如何生效 | [系统架构](docs/ARCHITECTURE.md) |
| 开发约定、任务和本地工具 | [协作宪章](AGENTS.md) · [看板与地图](docs/BACKLOG.md) |
| 过去做过什么，当时怎样验收 | [历史资料](docs/archive/README.md) |

在根目录运行 `node tools/project.mjs board` 打开看板，运行 `node tools/project.mjs map` 打开架构图。

## 本地启动与构建验证

1. **Windows 本机后端（可选）**　首次在仓库根目录执行 `npm --prefix server ci` 安装依赖，运行 `npm --prefix server start` 后从 `http://127.0.0.1:8787/` 查看门店色标与已同步场次。终端会列出局域网地址。类型检查和测试由[服务端 CI](.github/workflows/server-ci.yml)执行，本机可用 `npm --prefix server run typecheck && npm --prefix server test` 复现。
2. **构建 IPA**　向 `main`、`feat/**`、`fix/**` 和 `ci/**` 推送 `watch/**` 或[双端工作流](.github/workflows/build-unsigned-ipa.yml)的变更会触发 CI。其他分支可在 Actions 手动运行。安装包在 `ClimbProbe-unsigned-ipa`，组件预览在 `Phone-layout-preview` 和 `Watch-layout-preview`。手机附件中的 `journal-layout.png`、`phone-layout.png` 和 `recap-layout.png` 分别预览训练列表与设置、单场数据和复盘组件，均含浅深色与两种宽度。
3. **签装到真机**　先把整库导出到应用外并确认回读。用带 `HK421J6T7P` HealthKit 补丁的 `WatchBridge`（`n0wtide/WatchBridge@feat/healthkit-capability`，勿用未打补丁的 `v0.1.8`）将 IPA 覆盖签装到配对的 iPhone 与 Apple Watch SE。若校园网或隔离 Wi-Fi 传输大包超时，可改用个人热点或常规路由器。
