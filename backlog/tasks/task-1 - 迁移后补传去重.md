---
id: TASK-1
title: 迁移后补传去重
status: To Do
assignee: []
created_date: '2026-12-20T14:05:03Z'
labels:
  - phase-1
dependencies: []
references:
  - watch/iOSApp/Storage/PhoneStore+Relay.swift
ordinal: 1000
workflow_history:
  - at: '2026-12-20T14:05:03Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**迁移后 Watch 迟到补传可能重复累计把数**。旧快照已有 8 把，其中 3 把的场次迁移后才首次送达，待续与历史累计应仍为 8 把。核对 PhoneStore 收件与整库合并的差异，仅在首次写入快照边界内的历史时抵扣缺口。覆盖同一时刻、重复投递、撤回恢复及边界之后新增把数，无法确定归属时提示核对。
<!-- SECTION:DESCRIPTION:END -->
