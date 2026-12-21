---
id: TASK-1
title: 迁移后补传去重
status: To Do
assignee: []
created_date: '2026-12-20T14:05:03Z'
updated_date: '2026-12-21T05:24:12Z'
field_updated_at:
  labels: '2026-12-21T05:24:12.435Z'
  content: '2026-12-21T05:24:12.435Z'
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
**迁移后 Watch 迟到补传可能重复累计把数**。旧快照已有 8 把，其中 3 把的场次迁移后才首次送达，待续与历史累计应仍为 8 把。核对 PhoneStore 收件与整库合并的差异，仅在首次写入快照边界内的历史时抵扣缺口。覆盖同一时刻、重复投递、撤回恢复及边界之后新增把数，无法确定归属时提示核对。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 隔离样本中 8 把已含迟到的 3 把。补传、重复收件和导入合并仍为 8，新增 1 把后为 9。
- [ ] #2 撤回恢复和导出回读可复现，坏档不损原库。归属不明时保留冲突并提示核对。
<!-- AC:END -->
