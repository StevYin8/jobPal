# 当前启用入口的只读核验

本轮复盘与综合回归期间检查，未因此修改冻结源码。静态检查不能替代系统权限、真实交易或设备验证。总体目标仍 active。

| 实际路径 | 已核验的实现与证据 | 未完成项 |
|---|---|---|
| MainTabView → Dashboard / MailInbox / LocalReview / JoJoProfile | 四个实际标签；AI、探索、职业档案、CloudKit和数据库同步保持原关闭配置 | 不把旧ProfileView、旧通知设置或其他未挂载页面列作已启用入口 |
| 复盘周期→活动计数→列表→详情 | 本轮通过真实本地邮件导入与确认建立2/20/45天记录，实际阶段变更/归档，常规机9模型+1UI通过；UI含重启 | 本轮已补两台最大字完整通过、原八项8/8和核心矩阵8/8；整套初轮190/1及后续修复/复测分别保留 |
| 下一步提醒 | JobDetailView.NextActionEditor与NextActionNotificationManager实际调用系统通知接口 | `center.add`没有等待错误结果便把ID返回上层；权限/调度错误反馈与实际送达尚需修复和系统验证 |
| 加入系统日历 | 实际EventKit写入权限与EKEventEditViewController；只有delegate返回saved才记本地已添加；二次添加有明确说明 | 同意/拒绝、保存/取消、重复添加与改期/删除系统证据待补。文案已明确旧事件不会自动随JobPal修改，不把它误称双向同步 |
| 备份与恢复 | 实际fileImporter/fileExporter、导入预览、合并/替换、替换确认；本地坏数据会进入恢复页，原文导出仍可用 | 正常往返已有UI；损坏启动及替换取消需要专项UI证据 |
| 简历与JD附件 | 当前编译使用Views/Profile/ResumeManagementView；实际文件读取、预览、保存后独立副本、关联、替换/删除；容量沿用会员规则 | 缺失/损坏恢复、多份默认、导出取消、多图顺序与有内容的大字号预览待专项核验 |
| 工作流→会员入口 | JoJoProfileView实际挂载WorkflowManagementView；新增需要真实会员，未伪造Pro进行UI注入 | WorkflowEditor尚无草稿放弃确认；CustomWorkflowManager读取损坏数据没有错误反馈，后续save可覆盖不可读内容。需补恢复保护与实际保存/取消/重启路径 |
| 订阅页实际可达部分 | SubscriptionUpgradeView使用真实StoreKitManager购买和恢复；源码仍有硬编码价格/折扣，与Product.displayPrice未绑定 | 价格/加载失败重试、原生取消被Bool false误报失败、恢复普通订阅被提示无购买、无登录时兑换入口的解释需处理。旧取消订阅alert没有当前触发按钮，不能把未挂载分支当作已启用行为 |
| 语言/外观/个人资料/意向 | 当前原生入口，外观/资料/意向历史UI已覆盖；双语资源存在 | 全部已启用新页面语言切换及工作流文案一致性、设置放弃/保存/重启仍需专项核验 |
| 邮件与关于页 | d24fad4先保存后发布、断连可重试、读取失败保护；真实本地导入与mailto失败反馈有模型/UI证据 | 真实授权账号、本轮完整回归、OS拒绝网页URL路径不能由模型结果推断 |

以上是具体剩余工作，不以旧页面中的所有死代码扩大验收范围，也不将已发现的问题藏在“测试全绿”后面。所有后续修改仍限指定worktree和PR117，不启用任何关闭的远端功能。

NEEDS_REVIEW
