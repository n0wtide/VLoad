# VLoad · 个人抱石训练档案

Apple Watch 在岩壁旁记录尝试，iPhone 保存训练、复盘和待续线路。Windows 可选备份，默认关闭。[远端仓库](https://github.com/n0wtide/VLoad)沿用探针时期的包名 `ClimbProbe`。

## 现在先做什么

**当前做[路线图](docs/ROADMAP.md)的 02 训练复盘。** [开发包和验收进度](docs/STATUS.md)单独记录。进入单场即可听五问和写手记，手表还没同步时从训练页先写。在线整理默认关闭，使用前按[真机检查表](docs/plans/02-device.md)核对登录、用量和通知。手表能记下把数，当时为什么换动作、第二天手指感觉如何，还要靠自己的复盘。

截至 2026-12-21，已有记录全部来自测试。现在可以验证记录和统计方法。要判断自己是否进步，还需要积累真实训练。

iPhone 外观默认跟随系统，点「我的」右上角半圆图标可固定浅色或深色。订阅、语速和自动朗读在「我的 → 复盘与订阅」。要先离线记录，从训练页点「写手记」，收到手表记录后再点顶部「关联训练」。

## 开工入口

日常打开 `D:\Pi\watch-app`，从本地 `main` 开短分支。首次使用运行 `.\tools\setup-project.ps1`。

| 想知道什么 | 去哪里看 |
| --- | --- |
| 接下来做什么，为什么这样排 | [开发路线图](docs/ROADMAP.md) · [02 训练复盘](docs/plans/02-recap.md) · [03 同馆成长与训练投入](docs/plans/03-trends.md) |
| 已装版本、主线差异和待复测项 | [项目状态](docs/STATUS.md) |
| 数据存在哪里，纠错和补传如何生效 | [系统架构](docs/ARCHITECTURE.md) |
| 开发约定、任务和本地工具 | [协作宪章](AGENTS.md) · [看板与地图](docs/BACKLOG.md) |
| 过去做过什么，当时怎样验收 | [历史资料](docs/archive/README.md) |

在根目录运行 `node tools/project.mjs board` 打开看板，运行 `node tools/project.mjs map` 打开架构图。

## 本地启动与构建验证

1. **启动可选的 Windows 本机后端**：在 main 工作树根目录运行 `npm --prefix server start`，终端将打印 `http://0.0.0.0:8787` 与局域网 IPv4 地址；浏览器访问 `http://127.0.0.1:8787/` 查看门店色标与已同步场次明细（测试命令：`npm --prefix server run typecheck && npm --prefix server test`）。
2. **构建未签名 IPA（云端 CI）**　`main`、`feat/**`、`fix/**` 和 `ci/**` 上的 Watch 变更推送会触发 `.github/workflows/build-unsigned-ipa.yml`（`macos-15`）。其他分支可在 Actions 选择对应分支手动运行。流程先跑 Swift 测试与渲染，再编译打包。下载 `Phone-layout-preview`、`Watch-layout-preview` 和 `ClimbProbe-unsigned-ipa`。后端类型检查和测试由 `.github/workflows/server-ci.yml` 执行。
3. **签装到真机**：在 Windows 打开带 `HK421J6T7P` HealthKit 补丁的 `WatchBridge`（`n0wtide/WatchBridge@feat/healthkit-capability`，勿用未打补丁的 `v0.1.8`）将 IPA 签装到配对的 iPhone 与 Apple Watch SE。若在校园网/隔离 Wi-Fi 遇大包超时，用个人热点或常规路由器局域网直连同步。
