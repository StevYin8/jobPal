# JobPal · iOS JoJo 重构交接

2026-11-22当前候选df9ee21e修正切换语言后底栏滞留旧语言：主标签页观察既有LanguageManager，以当前语言作为TabView身份。相同严格原生用例在任何标签导航前检查四个标题，修复前0/1/0、退出65，修复后1/0/0、退出0且精确一项集合匹配，测试SHA相同。七张对照原图已实际查看；App48仅主debug二进制变化，实际安装与编译匹配，Logo6及三条QA职位字节、Documents6和原语言偏好保持。已冻结305份输入，当前完整普通209正在执行，SE四格尚未启动；新候选不能沿用下段f1的全量/八格绿色。证据见outputs/tab-language-regression-2026-11-22/REPORT.md。StoreKit、通知直达、实际日期改期、英文表单/结果页及原生审计等边界保持；整体目标仍在执行中。

上一个已完成全量轮次（f1a7f96）：2026-11-22冻结f1a7f96、305份工程输入：完整普通Regression终态209/0/0、209唯一且精确集合匹配，Add Interview及原8项同一完整轮次全部通过；普通四格同轮4/4，SE独立四格4/0/0、原生退出0、精确四项集合匹配。两台实际安装App各48份与同一编译包逐字节一致、Logo6保持。本轮共260张原生PNG、矩阵148文件，普通65及SE68种不同SHA原图全部实际查看；重复文件按SHA关联，视口外内容单列。SE最大字号求职进度中文标题完整，默认中文结果条件说明全文可见；最大字号尾部需滚动补证。普通QA职位5→4、Documents99→102且旧99文件字节保持；SE职位3→3、Documents6→6且旧6文件字节保持，不据数量声称全部字段不变。早先SE单格预检独立1/0/0不混加八格。此前567的208/1和创建失败录像保留，本次通过不证明旧失败根因；567原生审计0/3、16条尚未关闭。普通全量之后辅助诊断导出有simctl定位错误，保留该诊断限制，原生退出0及209/0终态不变。见outputs/form-progress-regression-2026-11-22/REPORT.md及两份binding/manual-review/installed-app-binding。StoreKit、通知直达、日历实际日期改期及英文实际UI仍独立核验，整体目标未完成；以下历史按原来源保留。

11月21日后续实际缺陷：搜索清除按钮默认字号仅约20×19pt，44pt区域边缘点击确实未清除查询。三份产品文件补齐最小44pt矩形点击区域及中英读屏名称后，相同原生测试从1/1变为2/0；已应用到任务worktree，Logo6及其余211份App文件不动。此新修复尚需刷新完整回归/八格，以下8c的209/八格为修复前冻结结果，不能直接沿用。证据见outputs/accessibility-followup-2026-11-21/REPORT.md。

复盘运行中真实系统字号专项1/0/0，标题/数量均20.333→63.333pt，实际进入两条记录；原五个字号警告对应节点均有运行时增长证据，但不宣称原生审计通过。两个下方视口全类型审查仍0/2、18条，与原三初始屏16条范围不同。StoreKit新官方修复线索和当前Xcode实际没有26.6运行时的目录核验见outputs/store-environment-validation-2026-11-21/runtime-followup.md，未安装新组件。

11月21日最新完整终态：冻结8c265d44097248a752b22fc5b356e1344454d995、305份项目输入，普通Regression **209/0/0（209唯一用例）**，Add Interview及原8项均在同一完整轮次通过；常规四格在209内，SE四格独立4/0/0，产品214份和App包48份逐字节一致，当前产品八格8/8。新244张原生PNG中矩阵132张，实际查看68张不同矩阵原图（常规24、SE44）。报告：`outputs/accessibility-regression-2026-11-21/REPORT.md`；以下200/5及“待刷新”均保留历史时点，不再代表当前终态。

两处测试输入修正为真实文件名右端定位/完整断言，以及语言选择后等待实际selected；没有放宽原断言。面试结果重开和大字号菜单原样通过独立及完整回归，早前单次失败原因未被证明，不推测性改产品。六份批准Logo保持；Logo原始八格PNG像素及专项均含原图案，撤回早前“空白/视口外”预览注释，未改产品渲染。真实系统字号在App运行中切换专项1/0/0，三个个人页文字节点完整入镜且实际增长；三页原生无障碍审计剩余16条不抹除。

独立最小StoreKit宿主也实际0/1/0：基本配置读回拒绝，交易数0，未查询产品或购买；与此前JobPal三个IDE失败分开记录，具体环境根因未证实。通知直达目标页严格断言、剩余无障碍发现、真机和完整VoiceOver仍未验收，整体不标记完成或发布。新专项分别见outputs/brand-viewport-validation-2026-11-21、system-font-validation-2026-11-21、store-environment-validation-2026-11-21。仅续原指定worktree与PR117 draft，无worker/queue/app-server、merge/release。

## 历史检查点

11月21日回归检查点：6fce样式后的普通轮未完成，顶层200/5/0（四个真实失败、一项主动取消）；SE四格4/0/0、66张PNG中实际查看20张。两处原生测试输入/状态等待修正独立2/0/0，原面试结果与最大字号复盘独立2/0/0，连续取消重开结果页专项通过；长卡片专项停在测试滚动门禁，不称产品失败或修复。当前完整普通包及常规四格仍需刷新，旧原8项全绿不能直接沿用。新证据见outputs/accessibility-regression-2026-11-21与outputs/ui-input-validation-2026-11-21。

11月21日无障碍续修：三页原生全类型审查仍0/3/0，八个Section标题改用现有文字色/动态字体后，发现从20条降到16条，四条小标题对比度警告消失；没有过滤原生问题。仅JoJoProfileView和LocalReviewView样式变化，需刷新完整普通回归/八格。系统手动路线确认通知开关存在且关闭，退回首页后的原严格复核仍2/1/0。新证据见outputs/accessibility-validation-2026-11-21与outputs/notification-route-validation-2026-11-21；以下209/八格通过仍绑定a4f，不冒充当前样式修复后的结果。

11月21日原生IDE追加：原配置、新建本地schema5、LLDB单体Debug三个SDK对照均0/1/0，原购买前门禁仍失败；storekitd拒绝测试配置写入，未购买、未弱化断言。通知拒绝IDE专项2/1/0，行动保留但目标设置开关仍缺失。产品214份、39份旧测试及六份Logo不变；主工程仅新增单项SDK测试计划与导航引用，私有配置/Debug设置不推广。报告见`outputs/ide-store-validation-2026-11-21/REPORT.md`，不再要求重复旧IDE手动步骤，原PR117保持draft。以下各段保留其历史时点。

11月21日追加独立证据：真实外链/协议正文与返回3/0/0；邮件不可读启动的阻止写入、相同原文件返回后重试、新保存及重启，准备/故障两个专项各1/0/0，旧业务与12份文档字节不变。该阶段产品214份及project.pbxproj仍与a4f50eba相同，新增专项已纳入显式计划并再次原生编译；不与普通209项混加。当前按原交接七项核验见`docs/testing/goal-audit-2026-11-21.md`，专项报告位于`outputs/external-validation-2026-11-21`与`outputs/mail-read-validation-2026-11-21`。StoreKit、通知目标设置页、真机与完整VoiceOver边界未解除，原PR117仍为draft。

2026-11-21桌面线程最新工程验证：仅在任务4efa5d2305a3已核验worktree继续，冻结源码a4f50eba，沿用PR117 draft及批准信封Logo。Add Interview、原8项均在完整普通Regression **209/0/0（209个唯一用例）**中通过；同源常规/SE×浅深色×默认/最大字号 **8/8通过**。297份编译文件无变化，244张原始PNG/矩阵132张，实际人工查看50张矩阵图。已有流程编辑数据绑定、JD已保存多图预览和真实文件往返均已修复验证；危险恢复与历史流程专项另行记录，不混加普通包。最新总报告为`outputs/file-selection-regression-2026-11-20/REPORT.md`，旧失败与取消保留。StoreKit预交易门禁、通知设置开关页严格断言、真机及完整VoiceOver仍未验收，不能宣称全部功能100%或发布。下文11月17日说明保留为历史。无worker/queue/app-server、merge/release，原checkout和原始备份未改。

交接日期：2026-11-17。用户要求将当前全部项目改动推送 GitHub，并由另一个 agent 接手。**这是开发中检查点，不是全量完成或上线声明。**

## 目标和 Git

原目标：保存并推送原代码；创建 iOS 开发分支；按 JoJo 陪伴规范整体重构，做成无需账号即可使用、所有实际入口有完整反馈的本地求职记录 App，并从用户、产品和测试角度验收。

- 仓库：`https://github.com/StevYin8/JobPal.git`。
- 接手分支：`codex/dev-ios-jojo-local`。
- 已推送的前序基线：`d4879f78d936a3399124c0cbc0a79e8db268e255`，位于 `dev_codex`，包含 Web 蓝色出发站与原先混合改动。
- 当前 iOS 工作在上述基线之后；本次交接提交包含源码、JoJo 素材、测试、设计文档、验收矩阵和模拟器截图。
- `.codex/hooks.json` 和 `.impeccable/review/` 是本机工作配置/临时截图，不属于产品代码，不随此次提交上传。不要误加机器配置或生产密钥。
- 不自动合并到主分支，不部署，不连接生产数据库进行测试。

先读 `AGENTS.md`、`JobPal-Ios/DESIGN.md`、本文件、`acceptance.md`；需要历史证据再看 `progress.md`。后者是时间顺序日志，旧的“失败/尚未完成”部分可能已经被后续记录解决，应以最新验证为准。

## 已完成的实质工作

### Web 和设计

Web B「蓝色出发站」已实施到现有页面与共享样式，保留原脚本和接口；有本地页面、响应式和专项回归证据。**没有部署，真实短信、支付、账户接口与生产数据未验收。** 参见 `docs/design/2026-11-13-web-redesign/implementation.md`。

用户批准的 iOS 方向是方案 3「JoJo 陪伴」，规范位于 `JobPal-Ios/DESIGN.md`。五个透明 JoJo PNG 已导入 Asset Catalog；蓝色语义主题、浅深色、共用陪伴组件已实施。现有 Web 本地预览此前可通过 `http://localhost:8768/` 访问，接手时须重新检查进程，不能保证跨机器仍运行。

### iOS 核心记录

- 四个实际标签保持首页/邮件/统计/我的；没有开启原先关闭的 AI、探索、职业档案等功能。
- 首页、职位详情、归档页改成原生导航和列表；真实添加、搜索、筛选、置顶、更多操作、确认归档/删除、恢复已有 UI 证据。
- 进度、下一步、面试添加/编辑/改期/结果/反馈与重启保持已有模型和界面证据。修正面试重复写入、日期时分不一致、异步提醒回调覆盖新状态等问题。
- 我的页、本地资料、求职意向使用原生表单，支持离线保存、放弃草稿和重启保持；修复初始化清空意向的问题。
- 主题、部分大字号和深色路径已验证；仍非全页面适配完成。
- CloudKit 因未配置容器保持关闭；本地版本不启动数据库同步。不要为消除报错而捏造容器或开启远端功能。

### 备份和简历

- `LocalBackupService` 实现带真实附件的导出、核对、补充/替换恢复、旧格式兼容、重复补充、损坏文件拒绝、附件失败回滚和核心坏存档防覆盖。
- 真实系统文件往返（导出→删除记录→导入恢复→重启）通过。损坏存档原文会保留，读取错误时阻止覆盖；UI 全部恢复分支仍需补齐。
- 原生简历列表/编辑、TXT/PDF 正文预览、系统导出、替换、职位关联/解除、重启与删除已跑通。
- 选择文件仅保留草稿，保存才复制；替换保留 ID、元数据和关联。删除只清理未被其他简历引用的自有文件，保护外部原件。
- `AddResumeView(existingResume:onComplete:)` 回调返回**已经保存**的简历，调用者不要再次添加。已修正两处旧 AI 调用。
- 沿用免费容量：20 条未归档职位、每职位 2 场面试、1 份简历；没有借视觉改版改变收费规则。

### 最新职位/JD 编辑阶段

- `AddJobView` 已换成原生表单：公司/职位必填、流程与阶段、可选投递日期、薪资地点、来源、关联简历、链接、JD 文字/图片、备注、联系人。
- `LocalJobDraft` / `LocalJobEditor` 统一草稿与保存。先写新图片、成功编码和发布记录，再清理旧图片；失败回滚新文件，不删除原附件。保留编辑期间未修改字段的最新值，不覆盖新面试、下一步和异步阶段更新。
- JD 文字和图片同时保留，选择优先展示控制详情顺序；最多 5 张，每张 25 MB。图片文件导入、预览、保存、取消移除、重启、实际移除后文字保留均已有成功 UI 证据。
- 图片列表使用缩略图，详情预览可缩放；按路径保护共享图片，删除职位取消下一步提醒并清理未引用附件。
- `JobStageEditor` 也改用同一保存入口；失效自定义阶段不能静默保存，流程已删除时可切回内置。

## 最新验证结果：不要把部分通过说成整包通过

| 证据 | 实际结果 |
| --- | --- |
| `/tmp/jobpal-ios-jojo-job-editor-model-v2.xcresult` | **22/22 通过**：职位编辑 9、备份 9、面试时序 4 |
| `/tmp/jobpal-ios-jojo-job-editor-ui-v1.xcresult` | **2 通过、1 失败，整包失败**。JD 文件完整流程通过；进度/下一步/面试回归通过；照片选择器流程失败 |
| `/tmp/jobpal-ios-jojo-resume-ui-v8.xcresult` | 简历真实导入、导出、替换、关联与删除闭环通过 |
| `/tmp/jobpal-ios-jojo-resume-compact-v2.xcresult` | iPhone SE 的最大辅助字号草稿、深色列表/表单两项通过 |
| `/tmp/jobpal-ios-jojo-backup-final-v8.xcresult`、`backup-visual-v10.xcresult` | 前阶段备份相关成功结果，详细范围见 progress.md |

另有简历 8 项模型测试以及资料/归档等较早结果，详见 `progress.md`。不同轮次存在重叠，不能简单累加为全应用覆盖率。Xcode 已完成最新应用及测试编译，`git diff --check` 通过。没有运行所有测试目标的全量绿色回归。

可跨机器保留的摘要：`job-editor-test-report.json`。截图与来源映射：`screenshots-job-editor/`、`screenshots-resume-flow/`、`screenshots-resume-compact/`，其他目录见 `progress.md`。`/tmp/*.xcresult` 仅在本机，未打包入 Git；换机器需重新测试。

## 第一接手点：已知失败

`LocalTrackerFlowUITests.testPhotosPickerImportsImageAndDiscardKeepsLibraryUnchanged` 在当前源码约 534 行查找照片缩略图失败，还未执行选择和确认。

已观察到系统面板正常打开，图库中有 JoJo 图片。测试使用 `label BEGINSWITH "照片，"`（中文逗号），但实际系统树是 **Image，identifier=`PXGGridLayout-Info`，label=`照片, 11月14日, 18:22`（英文逗号）**。所以已确认定位器与实际界面不一致；**尚未修正后重跑，也不能据此宣称照片导入成功或产品无缺陷**。

建议接手后先按真实树定位图块、选择、核对系统确认按钮，再验证回到草稿、取消不落盘，以及照片导入保存并重启。失败截图：`screenshots-job-editor/job-photos-picker-state.png`。不要依赖坐标猜测或注入“导入成功”状态绕过系统照片选择器。

## 尚未完成，按此顺序继续

1. 完成上述照片选择器完整流程；补 JD 多图排序/移除、表单深色/最大字号/SE、日期与流程选择的真实 UI 验证。现在只有部分分支有模型证据。
2. 邮件页的原生改造和本地闭环：导入、确认/忽略、避免重复、关联职位、未配置连接的恢复入口、失败与重试。保留原授权和隐私边界；不要为本地测试发真实邮件或调用生产接口。
3. 统计页口径与真实跳转、工作流管理、语言设置、关于页，清理错误跳转和不可执行入口。统计不能填造趋势或数量。
4. 系统日历与提醒：授权同意/拒绝、保存/取消、重复添加、删除与改期、设置跳转、实际提醒送达；面试删除与完整时间编辑。
5. 恢复 UI 的所有危险分支：启动时坏存档→原文副本→恢复、替换确认/取消、原始副本真实导出、坏配置保护；核对邮件原文与连接的备份范围。目前备份不包含邮箱凭证，不能用“全部数据”掩盖边界。
6. 简历多份库默认切换、缺失附件恢复、坏文件提示、导出取消、有文件时深色与大字号预览。
7. 按 `acceptance.md` 完成所有可见按钮及其返回、取消、错误、空态、持久化，全页面窄屏/深色/Dynamic Type 审查，并运行相关回归。最后执行实际完成要求的设计复核与文档收尾。

完整目标仍未实现，不能标记完成，不能发布。前述工作没有构成硬性阻塞；本次是用户主动交接。

## 代码地图与容易踩坑的点

- `Models/LocalJobDraft.swift`、`Services/LocalJobEditor.swift`、`Views/Dashboard/AddJobView.swift`：当前职位表单与图片事务；不要恢复“先删旧图片”逻辑。
- `Services/DataManager.swift`：统一记录/面试/简历持久化、关联与保护；可注入独立 UserDefaults 和文档目录，测试用 `startServices:false`。
- `Services/LocalBackupService.swift`、`Models/LocalBackup.swift`、`Views/Profile/DataImportExportView.swift`：备份/恢复。
- `Services/LocalResumeFileStore.swift`、**`Views/Profile/ResumeManagementView.swift`**：实际启用的简历实现。`Views/Resume/` 下有同名文件被目标排除，不要改错。
- `Views/Dashboard/JobDetailView.swift`、`JobStageEditor.swift`、`Views/Interviews/`：实际详情和面试流程。
- `Views/Profile/JoJoProfileView.swift`、`JobIntentionEditView.swift`、`Views/Common/JoJoCompanionView.swift`：原生资料和共享品牌。
- `JobPalTests/LocalJobEditorTests.swift` 等是隔离存储测试；`JobPalUITests/LocalTrackerFlowUITests.swift` 通过真实表单和系统面板，不使用假账号/会员。
- Resume 解码只存文件名并按当前文档根目录重建，导入副本不能随意放子目录。JD 图片位于 `Documents/JobDescriptionImages/`。
- iOS 26 的确认弹窗常暴露嵌套同名按钮，现有 helper 选内层；系统 Files 隐藏后缀、保留路径和滚动位置，先显式回浏览根目录再进“我的 iPhone”。
- 保持现有功能开关。不要读取后端生产配置，不修改系统 xcode-select，不重置用户改动，不开启 CloudKit 或网络同步。

## 本机继续运行

Xcode 位于外置盘，每条命令设置：

```sh
DEVELOPER_DIR="/Volumes/T7/Applications/Xcode.app/Contents/Developer" xcodebuild \
  -project "JobPal-Ios/JobPal.xcodeproj" -scheme JobPal -configuration Debug \
  -destination "platform=iOS Simulator,id=68F0EB9C-6BA4-4AFC-965E-92759CEDBFD4" \
  -derivedDataPath "/tmp/jobpal-ios-jojo-build" \
  -resultBundlePath "/tmp/jobpal-ios-handoff-photos-v2.xcresult" \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testPhotosPickerImportsImageAndDiscardKeepsLibraryUnchanged test
```

每次使用新的结果包路径，不删除旧证据；先检查对应进程是否已结束，不能因观察超时就重新启动测试。

- 主 iPhone 17 Pro / iOS 26.2：`1A499E7D-B8A9-4F81-9BD0-C0410DB53C77`。
- 文件 QA iPhone 17 Pro / iOS 26.2：`68F0EB9C-6BA4-4AFC-965E-92759CEDBFD4`。
- 窄屏 QA iPhone SE 3 / iOS 18.5：`675A9C09-B378-44ED-9F20-CF4DC6AC2570`。
- 项目 `JobPal-Ios/JobPal.xcodeproj`，scheme `JobPal`，bundle `com.stev.dev.JobPal`，手机目标，部署 16.6。
- 系统 xcode-select 指向 CommandLineTools；这会使测试诊断收集出现 simctl 找不到的提示。应看真正的测试结果，不能将诊断提示误判为某条已通过测试失败。
- 原生文件 UI 测试需要 QA 系统“文件”中的 `JoJo-JD-QA.png`、`JoJo-Resume-QA.txt`、`JoJo-Resume-Replacement-QA.pdf`。换机器需准备自己的独立测试文件；照片图库的 JoJo 可用 `simctl addmedia` 导入仓库现有 PNG。
- Git 全局代理曾指向失效的 7890；可按本机实际代理对单条 Git 命令覆盖，不修改全局设置；本机当前有效端口曾为 7897。
- 收尾遵循根 `AGENTS.md` 的 progress-sync，先本地入队；不要把入队称为已同步 Notion。
