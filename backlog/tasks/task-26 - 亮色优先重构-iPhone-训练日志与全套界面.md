---
id: TASK-26
title: 亮色优先重构 iPhone 训练日志与全套界面
status: In Progress
assignee:
  - '@codex'
created_date: '2026-12-24T13:28:25Z'
updated_date: '2026-12-24T13:57:34Z'
field_updated_at:
  content: '2026-12-24T13:57:34.094Z'
labels:
  - ios
dependencies: []
references:
  - watch/iOSApp/PhoneStyle.swift
  - watch/iOSApp/ContentView.swift
documentation:
  - docs/plans/02-recap.md
modified_files:
  - .github/workflows/build-unsigned-ipa.yml
  - README.md
  - docs/STATUS.md
  - docs/plans/02-device.md
  - docs/plans/02-recap.md
  - watch/Tests/Phone/PhonePreview.swift
  - watch/iOSApp/AddGymSheet.swift
  - watch/iOSApp/ClimbProbeApp.swift
  - watch/iOSApp/ContentView.swift
  - watch/iOSApp/DataScreen.swift
  - watch/iOSApp/PhoneStyle.swift
  - watch/iOSApp/PlanSettings.swift
  - watch/iOSApp/RecapCategoriesScreen.swift
  - watch/iOSApp/RecapComponents.swift
  - watch/iOSApp/RecapConfirmation.swift
  - watch/iOSApp/RecapConversation.swift
  - watch/iOSApp/RecapScreen.swift
  - watch/iOSApp/RecapSpeech.swift
  - watch/iOSApp/RelayScreen.swift
  - watch/iOSApp/ReviewPanels.swift
  - watch/iOSApp/SessionDetailScreen.swift
  - watch/iOSApp/SessionEditors.swift
type: enhancement
ordinal: 21000
workflow_history:
  - at: '2026-12-24T13:28:26Z'
    status: In Progress
  - at: '2026-12-24T13:57:34Z'
    checked: {ac: [3]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
离馆后先找最近训练、写下感受，回看时快速区分每场。统一训练、单场、待续、我的、复盘及编辑表单，兼顾浅深色。沿用 02 数据和授权流程，不改手表交互、存储、分析或 Windows。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 训练页突出最近一场，历史易扫读，筛选、补录、离线手记和待续归档仍可达
- [ ] #2 单场与五问优先展示行动和结果，可回看图表、逐条纠错、管理分类和设置，保留授权与删除确认
- [x] #3 浅深色下 320 和 393 点宽度的代表性 SwiftUI 预览可读，双端 CI 和 Release 打包通过
- [ ] #4 真机复核动态字号、键盘、外观切换与核心路径
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
统一色彩和排版，重排三页与单场详情，再精简复盘和表单，扩展布局预览，核对 CI 和设备待验项。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
feat/ios-journal 已在 86f3c7e 通过双端 CI 和 Release 打包（https://github.com/n0wtide/VLoad/actions/runs/51598486871）。已检查三组 SwiftUI 预览的浅深色及 320、393 点排版，修正分店名断行与地形图占位符。首页、时间轴与表单的实际触控、键盘及系统外观切换留待 docs/plans/02-device.md 实测，暂不关闭。
<!-- SECTION:NOTES:END -->
