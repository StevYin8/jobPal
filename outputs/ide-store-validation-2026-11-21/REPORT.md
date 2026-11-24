# 原生 IDE 交易与通知专项验证

2026-11-21。仅使用任务4efa5d2305a3工作树及自有模拟器 AE7F7B03-8F8F-4CFE-9CED-6E75A151A027（iOS26.4），实际在 Xcode 中执行 Product → Test。三种 StoreKit 对照均在原测试的购买前门禁失败，不能再把问题仅归于 CLI，也不能称购买、取消、待批准或恢复已验证。

| 原生 IDE 执行 | 通过/失败/跳过 | 实际终态 |
| --- | --- | --- |
| 主工程、原 StoreKit 配置、关闭测试调试器 | 0/1/0 | StoreKitTransactionTests.swift:30，本地配置读回门禁失败；没有进入购买调用 |
| 私有副本、Apple 新建本地 schema5、相同产品对象、关闭调试器 | 0/1/0 | 同一原门禁失败；新版本地配置未解决问题 |
| 私有副本、本地 schema5、启用 LLDB、仅 Debug 禁用 debug dylib | 0/1/0 | 同一原门禁失败；调试启动的变化没有修复 SDK 读回 |
| 主工程 NextActionDenied | 2/1/0 | 两项 SDK 常量通过；原 UI 严格断言在 NextActionSystemUITests.swift:60 失败，未找到“允许通知”开关 |

每行是独立结果，不合并成普通回归通过数。摘要、完整测试树、原生结果包路径与源码 SHA 分别在 `ide-sdk-v1-*`、`local-fixture-sdk-v1-*`、`debug-launch-sdk-v1-*`、`ide-notification-denied-v1-*`。主工程两个 xcresult 的原生标题仍为 “Copy of JobPal”；GUI 实际已命名 LocalStoreValidation，保留原文件名和来源，不以重命名伪造结果。

## 已确认的环境拒绝

主工程 SDK 失败时段的原生日志明确显示 storekitd 拒绝客户端覆盖，并报告 `OctaneSaveConfigurationRequest` 无资格及 App “not installed for development”。可公开事件摘录见 `ide-sdk-v1-daemon-refusal.json`，完整日志留在本地私有目录。这证明本次测试配置写入被拒绝，尚未证明由哪项签名、授权或运行时条件造成。

原配置在 Xcode 显示为已同步；没有执行其不可撤销转换。另用 Apple 新建文件模板生成独立本地 schema5，只复制原 SKU、价格、名称、描述及订阅组对象，在工作树 `.local` 的私有工程中作对照。其失败结果不构成替换主工程配置的理由。主工程 `Configuration.storekit` SHA256 仍为 `4f4c30dae1eda8dd7221bdc5d9b16cf81bbba3cebd831d6cb16bd24471d2f908`。

主工程首次 LLDB warm launch 卡在调试器加载并在停止时报告 RPC Server 退出，见 `ide-warm-launch-v1-outcome.json`；这次并未运行 SDK 测试。私有工程的单体 Debug 可进入 App main/UIKit 事件循环，但停止时仍有 RPC detach 错误，之后实际 SDK 测试仍失败。`ENABLE_DEBUG_DYLIB=NO` 仅存在于私有候选，未带回正式工程。

原生交易管理器只读查看时显示 No Transactions，创建交易按钮禁用；没有点击购买或手工创建交易。失败的 allTransactions API 不作为“空交易列表”的充分证据。保留原环境、价格、取消错误与 Ask to Buy 门禁，没有写入 Pro、账号状态、私有 entitlement 或放宽断言。

## 通知与数据

实际通知权限弹窗、拒绝后行动保留、未来截止时间编辑器的三张原生 PNG 已逐张查看，见 `screenshots.json`。结果可证明拒绝后行动保留及 Settings 到前台，不能证明已打开目标通知开关页；失败时的完整系统 UI 树留在原 xcresult，不上传整个系统日志。三张图不增加既有视觉矩阵的格数或审查数量。

专用 IDE 设备开始时没有业务记录；通知测试创建一条自有 QA 职位及行动。后续私有 SDK 对照结束，savedJobs 解码后逐字段相同，JSON 序列化字节发生变化；不称其字节不变。Documents 前后均为空。SHA 与实际比较边界见 `owned-host-data-preservation.json`，不提交原偏好或业务原文。

## 与完整回归的关系

`integrated-source-binding.json` 重新核对214份 App 文件和39份 a4f50eba 已有测试文件，均与该冻结提交字节相同；六份批准 Logo 也等于授权起点0593a4c。Xcode 对主工程文件的变化仅为挂接单项测试计划及恢复原 StoreKit 导航引用，所有既有构建设置、资源路径、阶段和 target 对象保持。原共享 JobPal scheme 与 Regression 计划未变；本次主工程 SDK 的303份输入仍等于实际编译清单。

已完成的普通 Regression **209/0/0、原8项全部通过、双机型八格8/8** 仍绑定 a4f50eba，详见 `../file-selection-regression-2026-11-20/REPORT.md`。此次没有重跑209项，也不将这些新专项说成全绿。主工程新增 `LocalStoreSDK.xctestplan` 仅选择已有 SDK 测试，便于复现；没有增加替代购买实现。

本轮独立 IDE 路径已经执行，不再要求用户重复相同手动步骤。剩余条件见 `../../docs/testing/native-validation-next-steps.md`：可运行 SKTestSession 的环境、通知目标设置页、真机与完整 VoiceOver。已配对手机在本轮只读清单中仍离线；没有向个人手机安装或覆盖应用。PR117 保持 draft，无 worker/queue/app-server、merge/release，不运行 progress-sync 队列。
