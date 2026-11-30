# JobPal · iOS JoJo 接续结果与交接

更新：2026-11-17。原交接的七项本地实施与验收已逐项推进，当前结果见 [验收矩阵](acceptance.md)、[测试摘要](continuation-test-report.json) 和 [时间顺序记录](progress.md)。照片选择器的原第一接手失败已经关闭。七项本地开发及场景验收已完成；正式 progress-sync 入队因工具缺失而未完成，不把整个目标称为已完成。

## 仓库与环境

- 仓库 `https://github.com/StevYin8/JobPal.git`，分支 `codex/dev-ios-jojo-local`；本轮修改保留在工作区，未提交、推送、合并或发布。前序基线 `d4879f78d936a3399124c0cbc0a79e8db268e255`，Web 既有结果见 `docs/design/2026-11-13-web-redesign/implementation.md`。
- 用户已经自行接受 Xcode 许可。当前 Xcode `/Volumes/Extra/Applications/Xcode.app`，26.6（17F113）；iOS 26.5（23F77）。仅对命令设置 `DEVELOPER_DIR`，没有改系统 xcode-select。
- 主 QA：iPhone 17 Pro `398BF641-FC1E-4A87-873B-6F675A5336AA`；窄屏 QA：iPhone SE 第三代 `C80210AF-A3FB-4D35-B5D9-CEAB6AA6BF64`。前机 UUID 与 `/Volumes/T7` 的运行命令已经过时。
- 项目 `JobPal-Ios/JobPal.xcodeproj`、scheme `JobPal`、bundle `com.stev.dev.JobPal`，部署目标保持 16.6。当前运行验证不包含真机或 16.6 runtime。
- 持久证据在仓库 `screenshots-continuation/` 与 JSON；本轮结果包已迁到 `/Volumes/Extra/Library/JobPal-QA/2026-11-17-results`，原 `/tmp/jobpal-jojo-*.xcresult` 为符号链接；本机结果不会自动跨机器保留。Extra 上保留 runtime 和故障 QA 快照；原始 MacMini 备份未改动。

## 本轮实质结果

1. **职位与 JD**：真实 PhotosPicker 导入、取消无残留、保存重启、双图排序/移除和深色预览；SE 最大字号校园流程、阶段、日期保存与清除。修复首页固定提醒区挤出搜索、原生日期控件宽度溢出，长内容共同滚动。
2. **本地邮件**：粘贴表单→用户确认/忽略→职位关联/新建→重启时间线，保留原文；防重复、容量、坏配置/原文保护、失败保留草稿后重试。长主题和正文共同滚动。未配置外部连接给出真实错误，不假报已连接或已同步。
3. **统计与设置**：同一快照计算并筛选实际职位、面试、阶段及已知日期；所有总览/阶段/日期列表可返回真实详情。面试统计改原生 List，包含真实概览、类型、公司、岗位、轮次及月份。工作流首次编辑正确初始化、放弃保护、阶段校验、保存重启、删除确认与职位解绑保护；保留 Pro 门槛。语言即时更新/重启；关于页只说明实际能力，复制有反馈。
4. **日历与通知**：真实 EventKit 保存/取消、重复取消、拒绝后设置；面试删除确认/取消，SE 日期/开始分钟/结束小时回读。提醒真实授权同意/拒绝和系统设置；单元测试核对 OS pending→delivered→清除，并保护异步旧回调。
5. **备份恢复**：修复首次导出丢失有效文件的生命周期问题，准备不可变临时文件，由 UIKit 正常模态呈现原生 Files 并等实际回调。主屏和 SE 的真实保存往返通过；普通/原文导出取消不报成功，坏 JSON、替换/核对取消与确认通过。专用 QA 坏存档启动→原文保存→强制替换→恢复重启通过，导出原文字节 SHA-256 与故障快照完全一致。
6. **简历**：TXT/PDF 实际导入/预览/导出/替换、关联/解除、删除；三份旧库默认切换重启、深色最大字号有文件正文、缺失附件恢复、坏 PDF 拒绝与导出取消均有 UI 证据。没有更改免费容量或开启 AI 解析。
7. **适配与回归**：默认/辅助最大字号、浅深色、375pt SE 与较大 iPhone按场景审查；长内容、系统面板和危险操作保留实际反馈。最后 SE 薪资上下排列、有效/无效值、保存/放弃重启和有数据统计复核均已通过；详细范围和未覆盖项见 acceptance.md。

## 最新测试依据

- **最终源码** `/tmp/jobpal-jojo-delivery-regression-v3.xcresult`：**137/137 通过**（136 单元 + 默认字号薪资 UI），零失败、零跳过。SE 最大字号薪资 `se-intention-final-v6` **1/1 通过**；有数据面试统计 `se-final-review-v4` 单项通过（该包薪资测试失败，已由 v6 修正通过）。

- `/tmp/jobpal-jojo-final-regression-v2.xcresult`：**138/138 通过**，零跳过；136 单元（65 XCTest + 71 Swift Testing）+ 2 UI（薪资有效/无效/保存/放弃，全部统计目标与返回）。早期记为 62 项时漏计了 Swift Testing。
- `/tmp/jobpal-jojo-backup-v15.xcresult`：真实备份保存往返 **1/1 通过**；`final-ui-v1` **3/3 通过**，涵盖原生导出取消、面试状态/归档/恢复/删除、进度/下一步/面试重启。
- `/tmp/jobpal-jojo-se-resume-v18.xcresult`、`corrupt-startup-v3.xcresult`：各 **1/1 通过**，对应完整恢复简历分支和坏存档恢复链。
- `/tmp/jobpal-jojo-mail-accessibility-v3.xcresult`：长邮件最大字号与 QA 清理 **2/2 通过**。v2 实际零执行，不作为证据。
- 其余独立范围、失败包中实际通过的单项及后续修复全部记录在 JSON，不把部分通过叫整包通过、不相加重叠轮次；没有宣称一次跑完整个 UI 目标全绿。

## 后续操作与保护

- 维持现有功能开关。AI、探索、CloudKit/生产同步保持关闭；不为通过测试捏造账号、会员、权限或导入成功状态。
- JSON 备份明确不包含邮件原文、待确认邮件、邮箱连接及凭据、登录信息和系统日历；已确认的职位历史事件包含在职位中。恢复后须按界面说明重新设置通知/日历。
- `Models/LocalJobDraft.swift`、`Services/LocalJobEditor.swift`：先写新附件和整体保存成功，再清理未引用旧文件；编辑合并保留期间的新面试与下一步。
- `Services/DataManager.swift`：持久化、事件确认与容量；`LocalBackupService.swift`：附件验证、恢复及回滚；`NextActionNotificationManager.swift`：提醒时序及仅清理自有通知。
- 实际简历在 **`Views/Profile/ResumeManagementView.swift`**，`Views/Resume/` 同名旧文件不在目标中。保存回调返回已保存简历，不要重复添加；文件名按当前文档根重建；JD 图片在 `Documents/JobDescriptionImages/`。
- `Views/Common/LocalFileExporter.swift` 需保留不可变文件直到原生面板实际完成；取消不能报成功。`AccessibleDatePicker.swift` 提供辅助字号滚轮。
- 邮件本地原文使用受保护、排除系统备份的独立原子文件；本地确认不写远端邮箱配置、不发网络请求。

## 本机重跑示例

```sh
DEVELOPER_DIR=/Volumes/Extra/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project JobPal-Ios/JobPal.xcodeproj -scheme JobPal -configuration Debug \
  -destination 'platform=iOS Simulator,id=398BF641-FC1E-4A87-873B-6F675A5336AA' \
  -derivedDataPath /tmp/jobpal-jojo-current-build \
  -resultBundlePath /tmp/jobpal-jojo-new-result.xcresult \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO -only-testing:JobPalTests test
```

每轮使用新的结果包。当前 xcode-select 指向 CommandLineTools 会使结束时的诊断收集报 simctl 找不到；应看真正测试结果。修改 UI 测试后曾遇到旧 runner 留存、漏执行新测试，须核对实际测试名和数量；测试全部结束后可仅卸载专用 QA 的 `com.stev.dev.JobPal.xctrunner` 再运行，保留产品 App 和权限/数据。不要在测试进行时卸载或启动冲突轮次。

Files 测试使用 `/tmp/jobpal-jojo-qa-inputs` 的独立 QA 文件，经原生文件面板选取；PhotosPicker 使用 QA 图库。故障快照在 `/Volumes/Extra/Library/JobPal-QA/2026-11-17-corrupt-startup`，仅为专用模拟器测试数据，不能把整份偏好或附件复制进仓库。真实备份、凭据、完整日志及机器配置不得随提交上传。

## 收尾工具限制

AGENTS 要求的 `/Users/stev/.codex/skills/progress-sync/SKILL.md` 和 `/Volumes/T7/Code/codex data sync/progress_sync.py` 均不存在。已按用户指定搜索 `/Volumes/Extra/Projects`，并检查恢复后的 skills/Extra 目录，只有旧引用，没有找到 Skill 或程序。没有执行 begin/record、没有入正式队列、没有同步 Notion；工程文档不是正式队列。开发验证继续进行，正式收尾限制单独保留。
