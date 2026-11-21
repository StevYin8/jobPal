# 行动编辑页从通知设置返回后刷新授权

真实复现：在专用SDK模拟器上打开既有QA行动编辑页，实际系统通知开关0→1，返回同一编辑页。02aa原产品仍显示“系统通知尚未允许”，原生测试**0通过/1失败/0跳过**。候选仅JobDetailView.swift一份App文件变化：按scenePhase进入active重新读取真实UN授权，并忽略已取消的旧读取；相同测试字节复测**1/0/0**。原生按钮、系统开关0/1断言、编辑页仍打开、标题保持以及警告/设置入口消失断言均未弱化。候选产品字节已推广到主工程，绑定见promotion-binding.json；完整普通包和SE须按新主源码继续刷新。

两个轮次均通过真实Settings UI将开关恢复为0；基线6张、候选7张原生PNG，共13张，实际人工查看4张不同原图，见manual-review.json。没有权限数据库注入、替换授权、伪通知或新建用户记录。专用设备保留原两条通知QA、Documents均0。基线即时前后所有职位字段一致；候选即时快照中两条记录的notificationIDs各0→1，仅此路径有差异。已有前台提醒重新调度异步完成后，追加只读快照证明两条记录全部字段均恢复测试前、IDs各0；原即时差异和false equality没有覆盖，见permission-return-v2-post-settled-data-check.json。不将异步调度元数据称为字节完全不变。

此专项允许在确认JobPal身份后手动进入实际通知页，仅验证授权返回刷新。它**不替代App按钮应直达通知页的原严格失败**，不声称通知跳转已验收。初次启动前检查误把XCTest运行器计为同名App，在任何测试/权限动作前停止；按Info.plist精确名称修正后才启动两个原生轮次，见preflight-identity-v1.json，不能把它算产品失败或通过。

私有输入各320份，仅候选App文件不同，测试及计划在inputs中保留。源哈希、命令、原生摘要、完整测试树、退出及数据检查分别按v1/v2留存；原始xcresult/日志/偏好仅留`.local/permission-return-validation-2026-11-21`，不公开原始数据。Apple官方API来源：[通知设置URL](https://developer.apple.com/documentation/uikit/uiapplication/opennotificationsettingsurlstring)。仅续指定工作树、批准Logo及PR117 draft，无worker/queue/app-server、merge/release。
