# 剩余原生专项的验证入口

2026-11-22当前候选df9ee21e修正切换语言后底栏滞留旧语言：主标签页观察既有LanguageManager，以当前语言作为TabView身份。相同严格原生用例在任何标签导航前检查四个标题，修复前0/1/0、退出65，修复后1/0/0、退出0且精确一项集合匹配，测试SHA相同。七张对照原图已实际查看；App48仅主debug二进制变化，实际安装与编译匹配，Logo6及三条QA职位字节、Documents6和原语言偏好保持。已冻结305份输入，当前完整普通209正在执行，SE四格尚未启动；新候选不能沿用下段f1的全量/八格绿色。证据见outputs/tab-language-regression-2026-11-22/REPORT.md。StoreKit、通知直达、实际日期改期、英文表单/结果页及原生审计等边界保持；整体目标仍在执行中。

上一个已完成全量轮次（f1a7f96）：2026-11-22冻结f1a7f96、305份工程输入：完整普通Regression终态209/0/0、209唯一且精确集合匹配，Add Interview及原8项同一完整轮次全部通过；普通四格同轮4/4，SE独立四格4/0/0、原生退出0、精确四项集合匹配。两台实际安装App各48份与同一编译包逐字节一致、Logo6保持。本轮共260张原生PNG、矩阵148文件，普通65及SE68种不同SHA原图全部实际查看；重复文件按SHA关联，视口外内容单列。SE最大字号求职进度中文标题完整，默认中文结果条件说明全文可见；最大字号尾部需滚动补证。普通QA职位5→4、Documents99→102且旧99文件字节保持；SE职位3→3、Documents6→6且旧6文件字节保持，不据数量声称全部字段不变。早先SE单格预检独立1/0/0不混加八格。此前567的208/1和创建失败录像保留，本次通过不证明旧失败根因；567原生审计0/3、16条尚未关闭。普通全量之后辅助诊断导出有simctl定位错误，保留该诊断限制，原生退出0及209/0终态不变。见outputs/form-progress-regression-2026-11-22/REPORT.md及两份binding/manual-review/installed-app-binding。StoreKit、通知直达、日历实际日期改期及英文实际UI仍独立核验，整体目标未完成；以下历史按原来源保留。

后续搜索清除真实点击区域修复已由同字节原生脚本从1/1→2/0验证并应用；仅Dashboard和中英字符串变化，当前需重新冻结、编译并执行完整回归/八格，以下8c通过仍按原来源保留。复盘实际字号专项1/0/0已补证另外两个节点；两个下方视口审计仍0/2、18条，未过滤。详见outputs/accessibility-followup-2026-11-21/REPORT.md。

StoreKit新增官方线索：iOS26.6发布说明有模拟器测试环境连接修复；当前Xcode实际组件目录只到26.5，没有26.6，未下载/安装或改系统工具选择。不要把发布说明当成本机已修复，见outputs/store-environment-validation-2026-11-21/runtime-followup.md。

2026-11-21。标题样式及两处原生输入修正后的8c265d44已经重新编译、完整普通Regression209/0/0，原8项同轮通过，当前产品八格8/8（同214份App源码、48份编译产物）。报告见`outputs/accessibility-regression-2026-11-21/REPORT.md`。下列专项有自己的环境前提，不能由普通包替代。

## StoreKit：独立IDE已执行，仍需有效的测试环境

本机CLI在专用iOS26.4及26.5中失败后，已实际在Xcode IDE执行三组对照：原配置/无调试器、新建本地schema5/无调试器、新建本地schema5/LLDB且单体Debug。每组均为0/1/0，在原StoreKitTransactionTests.swift:30门禁停止，未进入购买。原生日志显示storekitd拒绝测试配置写入；没有证据确定签名或系统授权的具体根因。原生报告与源码绑定见 `outputs/ide-store-validation-2026-11-21/REPORT.md`。

保留主工程SKU、价格、中文名称、取消错误和Ask to Buy读回门禁。不要再用相同输入重复运行来期待绿色，也不要将失败的私有配置或Debug设置推广为产品修复。需要已确认可运行SKTestSession的开发环境，先在其独立自有测试App中确认本地配置可写、可读，再继续本任务的购买/取消/待批准/恢复验证。没有授权真实付款或写会员状态。

本机独立最小App环境对照现已实际执行：5份输入、不含JobPal业务服务的宿主在自有26.4 CLI下0/1/0；disableDialogs/storefront/locale基本读回仍失败，交易数0，未查Product或购买。见`outputs/store-environment-validation-2026-11-21/REPORT.md`。这一步不再列为“尚未做”；最小宿主尚未做IDE对照，也没有证据确认具体环境根因。下一步需要不同的有效环境证据，或有明确新依据的原生环境调查，不能用重复同条件失败代替进展。

复现时仅打开本工作树的 `JobPal-Ios/JobPal.xcodeproj`。新增 `LocalStoreSDK.xctestplan` 只选择已有单项SDK测试，可在本地scheme的Test入口添加；原共享scheme和Membership计划未改。Derived Data和唯一结果包继续放在Extra，不覆盖历史证据。Apple关于[设置本地StoreKit测试](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)的说明用于确认配置流程，不保证能修复本机拒绝。

## 通知设置页与真机

产品使用[UIKit官方通知设置入口](https://developer.apple.com/documentation/uikit/uiapplication/opennotificationsettingsurlstring)，两个真实SDK常量测试已通过。新IDE拒绝专项为2/1/0，与原CLI严格失败一致：行动保留、系统Settings到前台，但未找到要求的“允许通知”开关；不能删去断言后称闭环。真实系统横幅送达已有独立通过记录。

后续实际手动导航 设置→App→JobPal→通知，确认允许通知开关存在且为关闭。退回设置首页后的原严格复核仍2/1/0；未改权限、断言或源码，报告见`outputs/notification-route-validation-2026-11-21/REPORT.md`。手动路线可定位设置，不证明App直达成功。

三页原生无障碍v3/v4均0/3/0，样式修复移除了四条小标题对比度警告，剩余16条保留，见`outputs/accessibility-validation-2026-11-21/REPORT.md`。下一步需在大字号/窄屏实际核对公司名、搜索框、流程与邮箱行，并核对底部栏遮挡报告，不能先过滤问题以获取绿色。

追加运行中实际系统字号响应1/0/0已补证个人页流程、邮箱、设置三个节点：large→最大辅助字号、frame实际增长且完整入镜，最后恢复large，见`outputs/system-font-validation-2026-11-21/REPORT.md`。这不消除16条原生发现，也不覆盖所有页面。Logo区域八格原始像素都含批准图案，早期空白/视口外注释已纠正；不要据此替换素材或修改渲染模式。

本轮只读设备清单中，已配对iPhone为离线。未连接或未确认当前安装/数据情况前，不向个人设备安装、覆盖应用或更改权限。连接后的第一步应是只读核验设备和现有应用，再确定隔离验证方式。有限模拟器截图不代替完整VoiceOver手势或真机验收。

仍只在任务4efa5d2305a3的已核验工作树继续；不修改原checkout或原始备份，不reset/stash/pull，不启动worker/queue/app-server，不合并或发布。
