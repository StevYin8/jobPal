# 三页原生无障碍审查与小标题修复

2026-11-21，实际在自有 iOS26.4 设备 AE7F7B03-8F8F-4CFE-9CED-6E75A151A027 执行 XCTest 全类型 accessibility audit。主页、求职复盘、个人页各一项；没有账号或 Pro 输入。计划 `LocalAccessibility` 独立于普通 Regression；不把新专项加入旧209项通过数。

| 轮次 | 通过/失败/跳过 | 证据与变化 |
| --- | --- | --- |
| v1 基线 | 0/3/0 | 未修改产品；原生报告对比度、大字号支持及可能裁切问题；35张PNG去重16份，均实际查看 |
| v2 | 未执行测试 | 诊断附件的CGRect格式化API编译失败；原结果保留，随后修正，不计作原生用例结果 |
| v3 定位 | 0/3/0 | 仅给每条问题附加标签/坐标，始终返回false保留原生失败；共20条发现 |
| v4 小标题修复 | 0/3/0 | 仅改两份产品文件中的八个Section标题；原生发现降为16条，四条小标题对比度警告消失 |

个人页“求职工具”“设置”及复盘页分组标题改用已有 `Color.secondaryText` 与相对字号 `.subheadline`。记录、计数、跳转和保存逻辑不变。v3/v4使用相同原生断言，无问题过滤；前后类型计数为：可能裁切7→7、动态字号支持5→5、Contrast failed 4→4、Contrast nearly passed 4→0，详见 `header-comparison.json` 和两份 `issues.json`。

剩余16条保留为未解决发现。部分报告指向底部系统栏下方的内容，部分没有返回元素，不能仅凭推测归为误报；QA长公司名、搜索框及流程/邮箱行的大字号风险也需继续核验。当前自动审查仍失败，未宣称三页或全应用已通过无障碍验收。

16份基线原图和元素裁剪图与原生35附件的SHA映射在 `baseline-image-map.json`；没有将重复PNG累加成额外审查格数。v3/v4原始xcresult及完整附件保存在本worktree `.local/accessibility-validation-2026-11-21`，Git只携带结构化证据及基线图，不上传偏好或完整日志。两条自有QA职位解码字段与空Documents保持，见 `data-check.json`。

源码边界见 `source-binding.json`：214份App文件仅上述两份样式变化，其余212份及六份批准Logo保持。普通209/0/0与八格8/8仍属于a4f50eba；这次样式修复需要刷新完整回归和矩阵，不能把旧来源称为当前新源码的编译结果。

[Apple的无障碍测试说明](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app)要求在真机使用VoiceOver完成任务；本机自动检查与图审补充该流程。配对手机本轮仍离线，未安装或覆盖个人设备应用。没有worker/queue/app-server、merge/release，PR117保持draft。
