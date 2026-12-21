---
id: TASK-19
title: 爬后语音补录
status: To Do
assignee: []
created_date: '2026-12-20T14:05:07Z'
updated_date: '2026-12-21T05:24:14Z'
field_updated_at:
  labels: '2026-12-21T05:24:14.650Z'
  content: '2026-12-21T05:24:14.650Z'
labels:
  - phase-2
  - next
dependencies: []
references:
  - watch/iOSApp/SessionDetailScreen.swift
documentation:
  - docs/plans/02-recap.md
priority: high
ordinal: 300
workflow_history:
  - at: '2026-12-20T14:05:07Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
iPhone 训练后可选口述或手记，记录本次策略、主观强度和身体感受，支持补述前次恢复。在线试验首选 GPT-6.3 Astra 中等推理强度，无需单独转写。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 离线能保存、改写、删除和跳过。只有用户确认的内容才参与回顾，不覆盖手表事实。
- [ ] #2 12 段样例核对场次、侧别、否定和歧义。关键误挂不得自动入库，在线未测须标明。
- [ ] #3 记录一次完整复盘耗时，以 5 分钟内完成为目标。
<!-- AC:END -->
