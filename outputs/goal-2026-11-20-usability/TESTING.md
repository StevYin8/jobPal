# 验证范围与复现

完整路径和源文件hash见final-source-sha256.json。所有命令均在指定4efa5d2305a3 worktree执行，按命令设置DEVELOPER_DIR=/Volumes/Extra/Applications/Xcode.app/Contents/Developer，不更改全局xcode-select。Xcode26.6/17F113，iOS26.5/23F77。

共同参数：`xcodebuild -project JobPal-Ios/JobPal.xcodeproj -scheme JobPal -configuration Debug -derivedDataPath .local/4efa-visible/DerivedData -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`。

- `cta-se-v1`：最初仅两项空态UI。最大字通过，默认字因忽略QA邮件后未等待行消失而定位失败；保留原包。增加等待消失/空态出现，没有改变生产分类或删除未知数据。
- `combined-v2`：目的地F51A9406-86A2-4346-BADC-9B32E94480FD，`-only-testing:JobPalTests` 加 `LocalTrackerFlowUITests/testEmptyHomePrimaryActionDefaultText` 与 `testEmptyHomePrimaryActionMaximumText`，动作test。结果160/0/0（158模型+2UI）。两项UI各包含明暗、冷启动、按钮尺寸/位置、实际点击、表单必填项禁用和取消。
- `final-regular-v3`：目的地37366ADF-00EC-4F7A-962E-562CAB8E00D5，`-only-testing:JobPalTests/MailConnectionDurabilityTests`，加上述空态两项、`testAboutEmailUsesSystemHandlerOrShowsActionableFallback`、三个`testLocalMail…`，动作test。结果15/0/0（9模型+6UI）。截图证实走了邮件应用未安装的真实fallback分支，未发任何邮件。
- `final-build-v5`：最终完整build-for-testing，覆盖最后双语断连文案和网页错误Alert通过presenting保留链接取值；无签名/发布操作。最终结果见原日志。

结果路径都以`.local/goal-usability-2026-11-20/<名称>.xcresult`保存，日志同名.log；结果目录重跑必须取新名称，不能覆盖历史。摘要/tests及原图由xcresulttool导出，不从日志字符串推断Passed。

9项MailConnectionDurabilityTests使用独立临时目录的真实ProtectedMailStore和JSON文件，存储接口边界模拟读取/写入、凭据删除失败。模型DTO不会写入UI邮箱或生产Keychain；QQ模型不调用远端撤销，凭据失败测试使用限定的测试删除闭包。没有假后端、假Pro、UI账号种子或全局数据重置。UI清理只触及明确QA前缀的记录/邮件；遇到未知数据拒绝删除。

最后仅修改了双语断连说明措辞及网页失败Alert的presenting取值，已经build-for-testing；未据此重新跑15项UI/模型。本轮没有重新跑历史完整177项或整个核心8格矩阵；后续最终候选需要最终综合回归。本轮只声称其实际覆盖的功能与场景。
