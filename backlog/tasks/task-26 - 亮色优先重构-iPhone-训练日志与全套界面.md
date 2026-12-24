---
id: TASK-26
title: 亮色优先重构 iPhone 训练日志与全套界面
status: In Progress
assignee:
  - '@codex'
created_date: '2026-12-24T13:28:25Z'
labels:
  - ios
dependencies: []
references:
  - watch/iOSApp/PhoneStyle.swift
  - watch/iOSApp/ContentView.swift
documentation:
  - docs/plans/02-recap.md
type: enhancement
ordinal: 21000
workflow_history:
  - at: '2026-12-24T13:28:26Z'
    status: In Progress
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
离馆后先找最近训练、写下感受，回看时快速区分每场。统一训练、单场、待续、我的、复盘及编辑表单，兼顾浅深色。沿用 02 数据和授权流程，不改手表交互、存储、分析或 Windows。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 训练页突出最近一场，历史易扫读，筛选、补录、离线手记和待续归档仍可达
- [ ] #2 单场与五问优先展示行动和结果，可回看图表、逐条纠错、管理分类和设置，保留授权与删除确认
- [ ] #3 浅深色下 320 和 393 点宽度的代表性 SwiftUI 预览可读，双端 CI 和 Release 打包通过
- [ ] #4 真机复核动态字号、键盘、外观切换与核心路径
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
统一色彩和排版，重排三页与单场详情，再精简复盘和表单，扩展布局预览，核对 CI 和设备待验项。
<!-- SECTION:PLAN:END -->
