# 剩余原生专项的验证入口

2026-11-21，当前交付提交7ed5f1b7；产品源码与已完整验证的a4f50eba一致。普通Regression209/0/0、原8项及同源八格已经通过，详见 `outputs/file-selection-regression-2026-11-20/REPORT.md`。下列专项有自己的环境前提，不能由普通包替代。

## StoreKit：需要一条新的IDE执行结果

本机CLI在专用iOS26.4及26.5中，均在SKTestSession保存配置和读回本地环境时出现Code3，购买尚未开始。当前SKU、价格、中文名称、取消错误和Ask to Buy读回门禁必须保持。[Apple开发者论坛](https://developer.apple.com/forums/thread/826971)记录了类似问题，也有升级后仍失败的报告，不能保证IDE路径一定成功。

1. 在外置盘Xcode打开本工作树的 `JobPal-Ios/JobPal.xcodeproj`，不要打开 `/Volumes/Extra/Projects/jobPal` 中的项目。
2. 选择scheme `JobPal`、test plan `Membership`，目的地仅选专用 **JobPal Local Store iOS26.4**（AE7F7B03-8F8F-4CFE-9CED-6E75A151A027）。不要选择个人设备或其他任务的模拟器。
3. 若IDE需要构建目录，在项目设置中将Derived Data设为本工作树 `.local/manual-store-validation-2026-11-21/DerivedData`；不要覆盖既有结果包。
4. Run使用scheme中已经配置的 `JobPal/Configuration.storekit`。可先Run本地App，等待启动完成后Stop；不用登录Apple账户或在界面点击购买。
5. 在Test Navigator中只运行 `StoreKitTransactionTests/testLocalSDKPurchaseCancellationPendingApprovalRestoreAndRevocation()`，不要直接运行整个Membership计划。
6. 告知首个结果：通过，或第一条失败/Code3文字。现有代码会在本地环境或错误覆盖未确认时停止；不要删除、跳过门禁或手工写会员状态。

这一步用于获取CLI之外的独立证据，不是授权真实付款或发布。新结果到达后，应按实际结果继续诊断；失败不能称为购买、恢复或待批准通过。

## 通知设置页与真机

产品使用[UIKit官方通知设置入口](https://developer.apple.com/documentation/uikit/uiapplication/opennotificationsettingsurlstring)，两个真实SDK常量测试已通过。原生拒绝测试能保留行动并打开系统Settings，但严格要求“允许通知”开关页仍失败；真实系统横幅送达已有独立通过记录。

本轮只读设备清单中，已配对iPhone为离线。未连接或未确认当前安装/数据情况前，不向个人设备安装、覆盖应用或更改权限。连接后的第一步应是只读核验设备和现有应用，再确定隔离验证方式。有限模拟器截图不代替完整VoiceOver手势或真机验收。

仍只在任务4efa5d2305a3的已核验工作树继续；不修改原checkout或原始备份，不reset/stash/pull，不启动worker/queue/app-server，不合并或发布。
