---
id: TASK-19
title: 爬后语音补录
status: To Do
assignee: []
created_date: '2026-12-20T14:05:07Z'
updated_date: '2026-12-21T06:24:17Z'
field_updated_at:
  labels: '2026-12-21T05:24:14.650Z'
  content: '2026-12-21T06:24:17.034Z'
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
扩展 iPhone 单场复盘。支持本地手记、口述草稿与跨场补述。可选用 GPT-6.3 Astra 中等推理强度整理成短记，保留原话，将确认过的线路思路、额外训练、当场感受和后续恢复关联到对应记录。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 离线能保存、改写、删除和跳过。只有用户确认的内容才参与回顾，不覆盖手表事实。
<!-- AC:END -->
