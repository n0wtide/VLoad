---
id: TASK-1
title: 迁移后补传去重
status: Done
assignee: []
created_date: '2026-12-20T14:05:03Z'
updated_date: '2026-12-21T10:02:01Z'
field_updated_at:
  status: '2026-12-21T07:38:04.650Z'
  labels: '2026-12-21T07:38:04.650Z'
  content: '2026-12-21T10:02:01.847Z'
labels:
  - phase-1
dependencies: []
references:
  - watch/iOSApp/Storage/PhoneStore+Relay.swift
  - watch/iOSApp/Services/LibraryTransferService.swift
documentation:
  - docs/archive/plans/01-baseline.md
  - docs/archive/specs/baseline-history.md
priority: high
ordinal: 200
workflow_history:
  - at: '2026-12-20T14:05:03Z'
    status: To Do
  - at: '2026-12-21T07:29:54Z'
    from: To Do
    status: In Progress
  - at: '2026-12-21T07:38:04Z'
    from: In Progress
    status: Done
    checked: {ac: [1]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
旧版迁移留下的累计把数可能和迟到的手表明细重叠。对照手表收件与整库合并，查明同一线路在快照边界内的缺口如何补齐，区分历史补传、重复投递和后续新增。统一历史查询、待续和手表回推对累计把数的处理，保留无法确定的部分供核对。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 撤回恢复和导出回读可复现，坏档不损原库。归属不明时保留冲突并提示核对。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
统一快照抵扣，分别验证补传、合并和恢复，保留无法解释的旧累计证据。
<!-- SECTION:PLAN:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
迁移、手表首次收件和双向备份合并共用历史抵扣规则。9b97674 的 macOS 隔离库测试通过，覆盖边界、纠错、撤回恢复、坏档、冲突与事务回滚。旧档可疑重叠只作提示。已有记录均为测试样本，设备数据保持原样。
<!-- SECTION:FINAL_SUMMARY:END -->
