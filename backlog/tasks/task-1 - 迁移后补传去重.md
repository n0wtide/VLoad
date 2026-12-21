---
id: TASK-1
title: 迁移后补传去重
status: To Do
assignee: []
created_date: '2026-12-20T14:05:03Z'
updated_date: '2026-12-21T06:24:00Z'
field_updated_at:
  labels: '2026-12-21T05:24:12.435Z'
  content: '2026-12-21T06:24:00.709Z'
labels:
  - phase-1
  - next
dependencies: []
references:
  - watch/iOSApp/Storage/PhoneStore+Relay.swift
  - watch/iOSApp/Services/LibraryTransferService.swift
documentation:
  - docs/plans/01-baseline.md
priority: high
ordinal: 200
workflow_history:
  - at: '2026-12-20T14:05:03Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
旧版迁移留下的累计把数可能和迟到的手表明细重叠。对照手表收件与整库合并，查明同一线路在快照边界内的缺口如何补齐，区分历史补传、重复投递和后续新增。统一历史查询、待续和手表回推对累计把数的处理，保留无法确定的部分供核对。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 撤回恢复和导出回读可复现，坏档不损原库。归属不明时保留冲突并提示核对。
<!-- AC:END -->
