# VLoad 系统架构

这里记录项目数据流。[项目状态](STATUS.md)区分已装包、主线与开发分支，[开发路线图](ROADMAP.md)说明尚在规划的能力。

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

## 02 开发分支的训练复盘

[手机主库](../watch/iOSApp/Storage/PhoneStore+Recap.swift)以复盘为修改单位，一次事务保存版本、录入时间、发起场次、对话和补述。原话通过消息 ID 关联，确认的补述按目标场次引用。未关联内容可以保留在草稿。只有个人场次中已确认、有原文依据的备注参与[类别统计](../watch/iOSApp/Domain/RecapClassification.swift)。类别、别名和撤销状态是数据，是否正式按当前不同目标场次数计算。

SQLite 与整库文件均升到 v2。升级时已有场次、从 v1 读入的训练标为测试。读旧文件先按旧编码校验摘要和数量。v2 额外保存复盘、原文、分类和测试标记。相同 ID、不同内容的复盘保留本地版本并另存冲突证据。清单准备状态、通知和钥匙串均不导出。Windows 同步包不含复盘。

手表新场次入库成功后，[手机异步准备清单](../watch/iOSApp/RecapNotifications.swift)。只有明确开启后到达的新训练可以自动请求，后台机会不足时保留基础清单。打开即冻结，定制失败不影响收件或回执。订阅登录使用系统 Safari 和本机回调，凭证只在本机钥匙串保存。[订阅客户端](../watch/iOSApp/Services/PlanSession.swift)把固定测试请求、核对用量和发送训练资料分开。退出或更换模型后需要重新验证。

[上下文](../watch/iOSApp/Domain/RecapGuide.swift)只提供本场及近期训练的必要摘要、确认反馈、恢复线索与分类名。用户可以在整理时另选一场历史。网络请求使用相对序号，回复只能提出[待核对的建议](../watch/iOSApp/Domain/RecapReview.swift)，不能修改手表数据。输入法提供文字，系统朗读文字，应用不录音。[计划与验收要求](plans/02-recap.md)

日常复盘无需连接 Windows。后续阶段分析由用户导出选定数据给桌面 Codex，报告单独导回，沿用训练记录 ID 和版本追溯来源。现有局域网核对服务职责不变。

跨模块定位运行 `node tools/project.mjs view`。本地地图只提供代码结构线索，运行时的跨设备行为以源码和测试为准。
