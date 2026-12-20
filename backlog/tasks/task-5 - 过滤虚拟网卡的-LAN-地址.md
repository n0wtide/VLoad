---
id: TASK-5
title: 过滤虚拟网卡的 LAN 地址
status: To Do
assignee: []
created_date: '2026-12-20T14:05:04Z'
labels:
  - phase-1
dependencies: []
references:
  - server/src/index.ts
ordinal: 5000
workflow_history:
  - at: '2026-12-20T14:05:04Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
`server/src/index.ts` 启动打印 LAN IPv4 时过滤 `FlClash` / `Radmin VPN` 等虚拟网卡，优先显示真实 Wi-Fi / 热点地址。
<!-- SECTION:DESCRIPTION:END -->
