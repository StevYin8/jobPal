# 本地原生文件专项

这些计划有顺序及输入前提，仅用于自己创建的专用QA模拟器。普通Regression排除LocalRecoveryUITests、LocalJDOrderUITests与WorkflowProtectionUITests；缺少输入或确认变量时专项会失败，不会假报通过。测试runner要求`TEST_RUNNER_LOCAL_FIXTURE_CONFIRMED=OWNED_DEVICE`。这只是测试前提，不传给产品作成功、会员或权限开关。

本轮专用设备为2484E5A9-FDD9-45AE-832A-7819762FFF50。不能在个人数据或普通回归设备运行替换恢复。每轮使用新xcresult路径，只刷新com.stev.dev.JobPal.xctrunner以发现新测试，刷新前后核对主App Documents和偏好SHA；不卸载主App，不reset/stash/pull。

| 计划 | 输入与顺序 |
| --- | --- |
| LocalRecovery | 新专用设备安装后，只有自己准备的坏savedJobs字节；真实有效UI导出的Recovery-QA-Valid.json及坏JSON Recovery-QA-Invalid.json放到该设备的原生Files本地provider。`TEST_RUNNER_RECOVERY_EXPECTED_COMPANY`为实际备份中的QA公司名。检查原文真正保存后，才确认恢复。 |
| LocalReplace | 上一项恢复成功后运行；会真实创建自己的额外QA记录，先取消替换验证仍在，再确认替换恢复至输入版本。 |
| LocalJDOrder | 恢复成功后，Files有不同PNG Recovery-QA-JD-A/B.png；实际多选导入、上移、保存、下移和取消。主机核对保存后图片字节B/A顺序及原始输入不变。 |
| LocalJDSequential | 与LocalJDOrder相同输入；分别打开两次系统选择器，每次只选A或B，固定A/B初始顺序。上移保存后核对B/A，取消下移并重启后仍B/A；不假定系统多选返回顺序。 |
| LocalJDPreview | 已有双图QA记录的只读预览。`TEST_RUNNER_JD_EXISTING_COMPANY`必须是实际JoJoQA-JDOrder-记录，依次打开第二/第一张。 |
| LocalResumeHistory | Files历史双简历备份Recovery-QA-LegacyResumes.json，通过实际恢复UI导入。`TEST_RUNNER_RECOVERY_RESUME_A/B`为该输入内UUID。当前免费状态不变，此计划不覆盖付费新增容量。 |
| LocalResumeRecovery | 上一项完成后，仅把生成的B派生附件完整保存在Extra，再移出专用设备Documents；偏好与输入原文件不变。Files另有Recovery-QA-Resume-Corrupt.pdf及有效Replacement.txt。真实拒绝、取消、保存后核对同ID、默认标记与附件SHA。 |
| LocalResumeVisual | 上一项恢复后，实际主题入口切深色，最大辅助字号打开B正文并返回。需要同一B UUID。 |
| LocalWorkflowProtection | 仅专用闲置QA设备；保留原偏好后只提供损坏workflow输入键，其他记录不变。有效Workflow-QA-Recovery.json必须来自真实原生导出并含现有附件。`TEST_RUNNER_WORKFLOW_RAW_FILENAME`使用全新Workflow-QA-Raw-名称，原文真实保存后才恢复。核对坏原文SHA、有效恢复后配置与全部旧记录/附件字节，禁止Pro或成功标记。 |
| LocalLegacyWorkflow | Files显式历史双流程Workflow-QA-Legacy-Library.json，通过真实备份恢复入口导入，无会员或成功字段。`TEST_RUNNER_LEGACY_WORKFLOW_A/B`为输入UUID，`TEST_RUNNER_LEGACY_WORKFLOW_A_NAME`及`TEST_RUNNER_LEGACY_WORKFLOW_A_STAGE_IDS`为导入后实际名称与逗号分隔的阶段UUID。计划按契约、草稿取消/同ID保存、实际拖动排序/删除顺序运行；最后只删除自己的A，保留B与所有旧职位/简历/附件。免费升级入口只验证加载错误重试与关闭，不推断购买成功。 |

系统Files本地provider与App私有Documents不同，不能假定私有文件自动可选。用公开simctl获取当前主App容器；原生测试安装可能迁移容器UUID，旧绝对容器路径不能重用。不得直接写导入成功、授权成功、购买成功或Pro状态。

每项在环境变量就绪后，用外置Xcode按既有方式build-for-testing，然后test-without-building，选择对应-testPlan。可移植摘要、编译来源、失败保留记录及有限人工审查见outputs/recovery-validation-2026-11-20。原始xcresult与输入备份只留Extra私有.local，不能当成仓库已携带。

坏流程专项可用`TEST_RUNNER_WORKFLOW_RECOVERY_STEM`指定同一已核对的Workflow-QA-历史备份，默认Workflow-QA-Recovery。恢复后应逐项核对该输入的预期流程及原先保留的B；真实恢复重新导入A是输入的预期结果，不能误称整个流程列表不变。
