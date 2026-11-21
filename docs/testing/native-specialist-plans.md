# 外链与邮件读取专项计划

另有独立 `LocalAccessibility` 原生审查：runner设置 `LOCAL_FIXTURE_CONFIRMED=OWNED_DEVICE`（CLI使用 `TEST_RUNNER_LOCAL_FIXTURE_CONFIRMED` 前缀），只在自有QA设备检查主页、复盘、个人页初始屏幕。使用全部原生audit类型，issue handler始终返回false，问题JSON含控件标签/位置，全部保留失败；不写入账号、Pro或业务数据。Regression显式排除此类，旧209项选择语义保持。报告见`outputs/accessibility-validation-2026-11-21/REPORT.md`；这不是完整VoiceOver或全页面审查。

仅使用任务4efa5d2305a3工作树与明确自有的QA模拟器。新增测试不修改产品逻辑；普通Regression显式不运行ExternalLinksUITests、MailReadProtectionUITests，避免在线依赖与受控故障输入进入常规包。主机环境变量通过TEST_RUNNER_前缀传给测试runner，不传给产品App。

LocalExternalLinks选择3项：默认/最大App字号下的三个真实协议页，以及关于页开发者联系地址和返回。需要LOCAL_FIXTURE_CONFIRMED=OWNED_DEVICE、联网、无Pro的QA数据。既有免费流程“+”真实进入升级页，不更改订阅状态。Safari标题、地址或返回不满足就按失败记录。

邮件专项分为两次运行，不能把整个类直接跑在日常设备上：

1. 只读核对当前容器、业务偏好及Documents SHA；邮件目录必须为空或明确全为本轮自有QA输入，连接必须为空。保存完整原始输入到Extra私有目录，禁止上传原邮件或偏好。
2. 设置测试runner的LOCAL_FIXTURE_CONFIRMED=OWNED_DEVICE，MAIL_READ_SUBJECT为本轮唯一JoJoQA-MailRead-前缀标题。运行LocalMailReadPrepare，必须原生1/0/0；核对实际保存的邮件及候选。源码测试只输入example.test原文，没有远端账户。
3. 确认App已停止。将原始messages.json在设备同卷改名保留，并先在Extra保留字节副本；只在空出的原路径创建明确自有无效JSON。不要改候选、连接、核心偏好或文档。跨盘rename会失败，不能据此删除原文件或覆盖既有路径。
4. 同一编译运行LocalMailReadRetry，runner使用相同标题。测试先要求错误出现、有效预览保存禁用、取消草稿及连接按钮禁用，再添加mail-read-awaiting-original-file附件。最多等待300秒，超时视为失败，不改变断言。
5. 看到本轮实际附件日志后，主机先检查无效输入、其他邮件文件、旧业务偏好及文档SHA均未变；将受控无效输入另存保留，再把保留的相同原文件同卷改名返回仅空出的messages.json。这是恢复测试输入，不是注入产品成功状态，也不是App自动修复JSON。
6. 测试继续真实点击重试、查看原邮件、保存新的恢复后邮件、重启核对。以xcresult终态为准，并逐对象核对原邮件/候选仍在、阻止的草稿不在、连接仍为空、旧业务与附件保持。失败时先保留结果与输入，再恢复自己的原文件，不reset或清空主App。

本轮实际执行设备为2484E5A9-FDD9-45AE-832A-7819762FFF50；结果在outputs/external-validation-2026-11-21、outputs/mail-read-validation-2026-11-21。每轮使用唯一日志、结果包和来源清单；不重写旧证据。不要将这些输入步骤用于真实账号或用户邮件。
