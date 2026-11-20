# 邮件读取保护与真实重试

2026-11-21，专用2484E5A9模拟器；全部实际产品文件214份及project.pbxproj与a4f50eba相同。本阶段只新增原生测试和证据。

| 结果包 | 结果与范围 |
| --- | --- |
| mail-read-prepare-v1 | 1/0/0；真实本地原文输入、预览、保存、重启，生成一条自有QA邮件及待确认更新 |
| mail-read-retry-v1 | 1/0/0；受控messages.json不可读启动、保留错误、有效预览禁止保存、连接按钮禁用、取消草稿、原输入返回后实际重试、新增保存及重启 |

测试前确认邮件目录为空，没有账户或连接。准备邮件经实际界面产生，使用example.test地址，不发送邮件。随后停止中的App原始messages.json先完整保存在Extra，并在设备同卷改名保留；仅在空出的原路径放入专用无效输入。其他候选与全部业务数据未修改。

原生断言达到mail-read-awaiting-original-file附件后，主机核对无效输入SHA、候选字节、既有业务偏好和12份文档全部未变，再移开受控无效输入，将保留的原文件同卷改名返回。实际App“重试读取”负责重新加载。**这证明读取恢复后的重试，不表示App会自动修复永久损坏JSON。**未注入UI成功标记、账号、Pro或权限。

最终原邮件及候选对象完整保留；新增一条实际保存的恢复后邮件，合计两条邮件、两个待确认更新；阻止保存的草稿没有落盘，连接文件仍不存在。职位、简历、面试、流程和12份既有文档字节不变，机器证据见mail-read-v1-data-verification.json。

共8张原生PNG，其中重试专项6张，实际人工查看4张：读取提示、有效草稿禁用保存、连接禁用、重启后双邮件列表。有限审查见visual-review.json。长邮件标题在列表允许省略，不把截图当作全文或完整VoiceOver验证。

只在这一种messages.json不可读输入上执行了原生故障专项；candidates/connections不可读仍有模型测试，不宣称三种均经过原生故障注入。原始备份、邮件正文、完整AX和日志不提交。

复现必须使用专用设备及显式LocalMailReadPrepare / LocalMailReadRetry计划，测试runner要求LOCAL_FIXTURE_CONFIRMED=OWNED_DEVICE和本轮JoJoQA-MailRead-前缀MAIL_READ_SUBJECT。详见docs/testing/native-specialist-plans.md。普通Regression不执行此类有状态输入，两个1/0/0不与普通209项相加。
