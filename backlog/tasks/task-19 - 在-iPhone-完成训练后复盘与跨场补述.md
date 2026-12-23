---
id: TASK-19
title: 在 iPhone 完成训练后复盘与跨场补述
status: In Progress
assignee:
  - '@codex'
created_date: '2026-12-20T14:05:07Z'
updated_date: '2026-12-23T15:29:46Z'
field_updated_at:
  status: '2026-12-22T04:53:28.092Z'
  assignee: '2026-12-22T04:53:28.092Z'
  labels: '2026-12-21T05:24:14.650Z'
  content: '2026-12-23T15:29:46.002Z'
labels:
  - phase-2
  - next
dependencies: []
references:
  - watch/iOSApp/SessionDetailScreen.swift
  - watch/iOSApp/Services/WatchRelayBridge.swift
  - watch/iOSApp/Storage/SQLiteMigrations.swift
  - watch/iOSApp/Services/LibraryTransferService.swift
documentation:
  - docs/plans/02-recap.md
  - docs/plans/02-device.md
modified_files:
  - .github/workflows/build-unsigned-ipa.yml
  - docs/STATUS.md
  - watch/Tests/PhoneBackendTests.swift
  - watch/iOSApp/DataScreen.swift
  - watch/Tests/Phone/PlanTests.swift
  - watch/iOSApp/Domain/PlanProtocol.swift
  - watch/iOSApp/PlanSettings.swift
  - watch/iOSApp/Services/PlanSession.swift
  - watch/Tests/Phone/PhoneStoreTests.swift
  - watch/iOSApp/ContentView.swift
  - watch/iOSApp/Domain/LibraryTransferModels.swift
  - watch/iOSApp/Services/LibraryTransferService.swift
  - watch/iOSApp/SessionDetailScreen.swift
  - watch/iOSApp/Storage/PhoneStore.swift
  - watch/iOSApp/Storage/SQLiteMigrations.swift
  - watch/Tests/Phone/RecapTests.swift
  - watch/iOSApp/Domain/Recap.swift
  - watch/iOSApp/RecapScreen.swift
  - watch/iOSApp/Storage/PhoneStore+Recap.swift
  - watch/iOSApp/ClimbProbeApp.swift
  - watch/iOSApp/Services/WatchRelayBridge.swift
  - watch/iOSApp/iOSSyncCoordinator.swift
  - watch/iOSApp/Domain/RecapGuide.swift
  - watch/iOSApp/RecapNotifications.swift
  - watch/iOSApp/RecapSpeech.swift
  - watch/iOSApp/Storage/PhoneStore+Preparation.swift
  - watch/Tests/Phone/RelayBackfillTests.swift
  - watch/iOSApp/Domain/RecapReview.swift
  - watch/iOSApp/RecapConversation.swift
  - watch/Tests/Phone/RecapCategoryTests.swift
  - watch/iOSApp/Domain/RecapClassification.swift
  - watch/iOSApp/RecapCategoriesScreen.swift
  - watch/Tests/Phone/PhonePreview.swift
  - watch/iOSApp/ReviewPanels.swift
  - README.md
  - docs/ARCHITECTURE.md
  - docs/ROADMAP.md
  - docs/plans/02-recap.md
  - docs/plans/02-device.md
  - watch/Tests/Phone/PlanTransportTests.swift
  - watch/iOSApp/PhoneStyle.swift
  - AGENTS.md
  - watch/iOSApp/SessionEditors.swift
  - watch/iOSApp/RecapComponents.swift
  - watch/iOSApp/RecapConfirmation.swift
  - watch/iOSApp/AddGymSheet.swift
  - watch/iOSApp/RelayScreen.swift
priority: high
type: feature
ordinal: 300
workflow_history:
  - at: '2026-12-20T14:05:07Z'
    status: To Do
  - at: '2026-12-22T04:53:28Z'
    from: To Do
    status: In Progress
  - at: '2026-12-22T05:16:33Z'
    checked: {ac: [5]}
  - at: '2026-12-22T05:28:58Z'
    checked: {ac: [2]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
训练结束后准备一份固定五问清单，轻度定制完成后通知直达。微信输入法或打字集中回答，系统朗读，按需补问，确认后归档。仅用 ChatGPT 订阅内额度，允许选择可用模型。手记可独立离线使用。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 2A 现有自签真机完成 Sign in with ChatGPT、订阅授权及一次完整回复。验证额度来源、模型选择、重启与重签，授权或限额失败不切付费渠道。
- [x] #2 2B 离线可存草稿、确认、改写、删除、跳过、改挂场次。重启和备份恢复不丢原话及关联，旧测试记录与真实复盘分开。
- [ ] #3 2C 新场次入库后准备固定五问，完成时一次通知直达并能朗读。重复收件不重复调用，VPN 未连、无后台时间或拒绝通知仍可直接答题。
- [ ] #4 2D 集中回答后按需补问。事实、自述、推测分开，归属模糊可留草稿，确认后才进入回顾，手表记录和评分不变。
- [x] #5 2E 三个不同场次确认相似备注后自动新增类别并关联历史。测试样本、同场重复、重试和重复导入不增加场次数。
- [ ] #6 2F 记录 CI、备份往返、异常恢复与真机全流程证据，核对直接受影响的文档和使用耗时。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
先做 2A，只以无个人信息的测试文字验证授权、用量和模型回复。按 docs/plans/02-recap.md 逐项记录证据。若直连受阻，记录原因并继续独立的离线部分，保留在线验收项。

2A 与 2F 补测。用内存凭证和拦截请求模拟目录新增、换模型、重建客户端、模型下线和退出。验证实际请求模型，确认切换后重新核对用量，模型消失或退出后停止自动请求。只改测试和验收记录，不访问真实账号，不代替真机重签。

依照 docs/plans/02-recap.md 的界面规格实现新版 iPhone 复盘与订阅、备注、五问和亮色主题。用两种外观的真实 SwiftUI 组件渲染检查排版，重跑 Release，保留真机验收。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2A 已加入订阅授权、账户模型选择、用量确认与固定文字测试。Windows 无 Swift/Xcode，WatchBridge 重签 iPhone、真实账号与用量尚未验证。保留 AC1，继续独立离线功能。

2A CI 50976584979 已通过规则测试、订阅协议模拟、布局与 Release IPA 打包，未进行真机调用。2B 增加离线草稿、跨场补述、测试隔离与备份 v2，保留 v1 导入。

2C 在新场次收件后异步定制，加入基础五问、通知、朗读与冻结测试。锁屏、捷径、VPN 和耳机仍待真机核对。

CI 50977626407 暴露备份预览修饰符挂错与 v1 升级后测试样本标记的断言差异，已修正。2D 实现先保存再发送、限轮补问、引用核验和人工确认。

2E 新增候选、正式类别及原话回查。按确认后的目标场次去重，支持同义合并、改名、撤销和重算，增加隔离库测试。

2D CI 50978005964 与 2E CI 50978250064 均通过。2F 新增用量二次核对、自动定制启用时间、按目录选择中等推理、清单布局及完成去重测试。

4c16327 完整 CI https://github.com/n0wtide/VLoad/actions/runs/50978729611 通过。已校验本地 IPA 摘要和双端程序，检查两种宽度的五问布局。2E 的候选三场提升、原话、别名合并及去重由 RecapCategoryTests 证明，模型是否稳定识别同义词仍须实测。其他 AC 等待自签 iPhone、个人订阅与手表实测，详见 docs/plans/02-device.md。

补强 2A 和 2B。增加 URLProtocol 模拟的刷新、费用开关、断流、撤销和超限测试，明确拒绝时持久停用自动定制。用旧 SQLite 表结构直接验证升级、跳过与续写。

5886569 完整 CI https://github.com/n0wtide/VLoad/actions/runs/50979791347 通过。2B 经 SQLite v1 直接升级、隔离库重开、跳过续写、确认、删除、改挂和 v1/v2 文件回归验证。额外验证了订阅客户端轮换、拒绝、额度及断流。新版包在 build/5886569，已校验 SHA-256 和双端程序。自签真机与个人账号授权仍待证据。

2026-12-22 真机反馈：用户确认 iPhone 登录成功，可正常看到账号模型列表。尚未确认固定测试文字的完整回复、费用来源、切换模型和重签，保留 AC1。实测包提交号待核对。

2026-12-22 用户确认固定文字测试显示「已完整接收」。只读核对官方用量页，套餐授权及额外费用保护符合要求，不记录账号、余额和限额。具体模型名、回复原文、切换模型、重启与覆盖重签仍待核实。

真机验证期间复查 2B 至 2D。修复未关联手记选场时误填待定补述，训练晚到时就地刷新场次，关联手记后清理提醒。新增连续补传、晚到清单和模糊归属测试。用量链接同步至官方当前页面。

211e85a 已通过 https://github.com/n0wtide/VLoad/actions/runs/51020487304 ，本地已核对三个构建附件摘要、IPA 的 SHA-256 和双端程序。晚到场次与待定补述已通过隔离库回归。

2026-12-23 补测 1ff3345 已通过 https://github.com/n0wtide/VLoad/actions/runs/51287039505 。拦截网络验证模型切换与推理参数、重建客户端后保留用量门槛、下线后不回退及退出后禁发。未访问真实账号。App 源码与 211e85a 相同，真机按 docs/plans/02-device.md 分开记录普通重开与覆盖重签。

按 Figma 备用页搭建我的、订阅验证、备注管理、五问朗读和确认界面，默认跟随系统，持久化手动外观。加入两种主题与 320/393 点布局预览。

2026-12-23 新界面 b8bf174 双端 CI https://github.com/n0wtide/VLoad/actions/runs/51307213634 第三次运行通过。已核对三个附件 SHA-256、IPA 与构建日志一致及双端程序。已查看 320 和 393 点宽度的浅深色组件预览。自动与手动朗读的推测分段已有回归测试。签装、实际听感和外观持久化待真机核对。
<!-- SECTION:NOTES:END -->
