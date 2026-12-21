# VLoad 系统架构

这里记录本地主线已经实现的数据流。[项目状态](STATUS.md)区分已装包与主线，[开发路线图](ROADMAP.md)说明尚在规划的能力。

## 一场训练从哪里来，保存在哪里

| 端 | 现行职责 |
| --- | --- |
| [Apple Watch](../watch/WatchApp) | 采集训练、尝试和健康数据。结束时先封存，再评耗能，关闭摘要后投递最终记录。未确认的场次留在本地等待重传。 |
| [iPhone](../watch/iOSApp) | SQLite 主库保存场次、岩馆色标快照、原始手表包、纠错、撤回和归档。负责复盘、待续计算、整库备份与恢复。 |
| [Windows](../server) | 局域网副本与核对页，默认关闭。手机单独工作。旧服务存在并发版本覆盖窗口，换包用手机整库导出。 |

手表通过 WatchConnectivity 送入[收件桥接](../watch/iOSApp/Services/WatchRelayBridge.swift)。[手机入库](../watch/iOSApp/Storage/PhoneStore+Sessions.swift)在同一事务内保存场次、历史缺口、冲突证据和回执。重送原包不会覆盖手机纠错，同场异包单独隔离。手机回推岩馆和待续目录，超限时走文件传输。共享结构见 [Shared](../watch/Shared)。

## 同一条线如何计数

单场只算本场有效尝试。历史累计、待续与回推共用有效明细和剩余旧累计。按线路 UUID 关联，保留岩馆校验。撤回、恢复和纠错改变有效明细，归档控制线路是否出现在待续中。

[历史抵扣](../watch/iOSApp/Services/PhoneRelayEngine.swift)在首次迁移、手表收件及[整库合并](../watch/iOSApp/Services/LibraryTransferService.swift)时使用。对于快照所在库原先没有的场次，优先取原始手表包中未撤回的尝试。发生时间不晚于快照的已知把数抵扣缺口，之后的尝试正常累加。无法精确对应时保留证据。旧档已有的可疑重叠只提示核对。

## 换包和恢复

整库 JSON 包含本地岩馆、场次与历史色标、尝试及撤回、评分、备注、可用的手表原包、归档、旧累计缺口和冲突证据。回执、临时任务、可重建摘要和单独查询的 HealthKit 心率样本不随档案恢复。合并保留现有记录，整库替换先校验候选库并保留必要的恢复副本。[测试与边界](archive/specs/baseline-history.md)

跨模块定位运行 `node tools/project.mjs view`。本地地图只提供代码结构线索，运行时的跨设备行为以源码和测试为准。
