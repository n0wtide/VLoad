---
id: TASK-25
title: 在手机归档和回看阶段报告
status: To Do
assignee: []
created_date: '2026-12-21T05:25:31Z'
updated_date: '2026-12-22T04:47:46Z'
field_updated_at:
  content: '2026-12-22T04:47:46.860Z'
labels:
  - phase-3
  - later
dependencies: []
references:
  - watch/iOSApp/Services/LibraryTransferService.swift
documentation:
  - docs/ROADMAP.md
  - docs/plans/02-recap.md
type: feature
ordinal: 800
workflow_history:
  - at: '2026-12-21T05:25:32Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
手机保留日常趋势。用户定期导出选定范围给桌面 Codex 分析，带来源的报告单独导回 iPhone 回看。桌面复盘时可评估新类别是否值得新增专用字段，无需常驻代理。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 可导出选定训练和确认记录，包含稳定 ID 和版本。桌面 Codex 分析结果能单独导入并回查场次或原话。
- [ ] #2 重复导入不产生重复报告，不修改训练事实。保留旧报告，纠错后能识别受影响的结论。
<!-- AC:END -->
