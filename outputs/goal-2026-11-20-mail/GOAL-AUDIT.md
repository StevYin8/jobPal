# 完整目标核验 — 邮件持久化阶段更新 2026-11-20

目标保持用户原范围：恢复 main 可调整阶段轨道，按求职者任务重构复盘，使用图5信封Logo，所有实际启用功能真实闭环；HANDOFF.md 的未完成分支不能因旧150项测试通过而忽略。上一目标轮属于实际进展：形成d99c699与150项测试/8格矩阵证据；本轮继续完整审计。

只操作4efa5d2305a3 worktree；起点d99c699。原checkout、原备份和原有修改不动；不reset/stash/pull、不启动worker/queue/app-server，不merge/release。继续PR117。

| 要求 | 当前证据 | 判定/下一步 |
|---|---|---|
| 原可调整进度条 | StageTrack + JobStageEditor；d99c699八格真实点选/取消/保存/两次重启 | 基本闭环已有证据；自定义流程、多轮/终态/归档回退完整UI分支尚需补查 |
| 对用户有用的统计 | LocalReviewView真实活动、近期行动、当前分布与回看；LocalReviewMetrics 9契约测试 | 已实施；要补真实多数据状态的周期/列表/详情一致性UI，不能只用模型证明所有跳转 |
| 指定信封Logo | 找到 /Volumes/Extra/Restored-2026-11-16/Profiles/.openclaw/project-teams/agents/jobpal-lead/media/outbound/jobpal-jojo-envelope-A-v2.png；图5与当前图标/关于页实际查看 | 形象相符，六个已批准资源哈希不变。原图是展示图，不整页塞入AppIcon；原图与附件文件哈希不同。启动入口/主屏缓存仍需核验 |
| 宣传与实际能力一致 | 关于页仍宣传AI、JD智能匹配、跨平台完全互通，flags均未启用这些能力 | 本轮移除不实功能卡，改中英本地能力/备份说明，保留Logo；字体改语义字号。常规iPhone两项UI及SE最大字号一项通过 |
| 邮件导入/确认/忽略/去重/重试 | MailInboxView/MailConnectionsView/Manager存在真实连接服务；未发现离线文件/粘贴导入入口 | 未完成全UI证明；保留授权隐私边界，不假造邮箱或调用生产测试 |
| 邮件忽略失败反馈 | MailTrackingManager.ignoreCandidate 先改state再try? persist；removeCandidate/clearCandidates同样吞错 | 本轮实现先保存再发布、失败反馈和重试，135模型目标通过（新增9项）；仍需真实UI验证，见本目录REPORT.md |
| 所有可见外链反馈 | AboutUsView.openURL只在canOpenURL为真时调用，失败静默 | 仍待补失败说明/恢复路径，不通过删入口规避 |
| 系统日历/提醒 | 现有代码及InterviewScheduleTests；旧记录声明系统权限/真实送达未测 | 同意/拒绝、取消/保存、重复与改期/删除仍需真实系统UI证据 |
| 备份危险分支 | 正常备份往返已通过；DataImportExportView有坏存档恢复UI | 启动损坏→原文导出、替换确认/取消、坏配置等仍未完整验证 |
| 简历/附件 | 正常TXT/PDF全流程及文件保护模型已有证据 | 缺失/损坏恢复、多份默认、导出取消、有文件AX预览、多图排序待查 |
| 设置/语言/流程管理 | 真实入口在JoJoProfileView | 保存、取消、重启及错误分支仍待补 |
| 全面视觉与无障碍 | d99c699八格132截图；本轮新增关于页AX实测 | 不等于所有页面/数据状态笛卡尔矩阵或完整VoiceOver手势验证 |
| 最终回归/交付 | d99c699历史150/0/0；本轮仅针对关于页相关UI，3次执行通过 | 新变更后的最终全量回归未执行，完整目标保持active，不能标完成 |

本轮截图来自真实XCTest附件，未注入账户、Pro或假后端状态。新测试只设置语言和系统字号。常规机截图已人工检查；SE截图亦已人工检查，最大字号功能文案可滚动到达。证据原包在同worktree `.local/goal-2026-11-20/evidence/`。

NEEDS_REVIEW

本轮完整模型结果与未完成项以同目录REPORT.md为准。同步游标写入顺序、连接设置失败反馈及离线输入UI尚待完成，不能声明全目标达成。
