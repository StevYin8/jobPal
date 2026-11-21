# 切换语言后的底栏标题刷新

已在真实界面及原生用例中复现：选择 English 后，个人页变为英文，底栏仍显示首页/邮件/数据/我的。修复前严格用例终态 **0/1/0、原生退出65**；检查发生在任何标签导航之前，Home 等待5秒未更新。原始PNG已实际打开查看，确为页面英文、底栏中文，见 tabs-before-fix-v2-screenshots.json。

修复前使用与 f1a7f96 完整209/0及八格通过完全相同的48份App文件，305份输入只补强现有语言UI用例，没有修改产品。第一版检查在重新点击标签之后进行，实际1/0/0、原图底栏已变英文；它证明额外导航后正常，不能替代立即切换检查。两版结果分别保留，不将前者当作修复。

候选来源 `df9ee21edb6a27d010f09949aa729de40e7f00d6`：主标签页观察已有LanguageManager，TabView身份跟随当前语言；保留导航协调器和实际数据，原有翻译键值未改。相对失败版，305份输入仅 MainTabView.swift 不同，严格UI测试SHA保持 `eb5c999560bd0871e0dabb5992c81933596a04a243ffd7aa7aee6d0847b3f505`。原生编译退出0，48份App仅JobPal.debug.dylib不同；批准Logo6保持。

修复后同一严格用例已终态 **1/0/0、原生退出0、精确一项集合匹配**；英文立即更新、重启保持、切回中文立即更新和中文重启均通过。实际安装App48与新编译逐字节一致，QA职位字节、Documents6与原语言偏好保持。修复前后测试SHA相同，没有弱化断言。修复前1张、修复后5张及第一版导航对照选定1张原生PNG共7张均已实际打开查看，见native-language-screenshots-manual-review.json。本候选完整普通209已启动、正在执行，SE四格尚未启动，两者串行；尚无新全量终态，命令见regular-full-v1-started.json。早先 f1a7f96 的209/0、原8项同轮8/8及八格结果保持原来源，详见 outputs/form-progress-regression-2026-11-22/REPORT.md。

手动检查已恢复原来的跟随系统语言，恢复后所有偏好键相等、三条QA职位字节与六份Documents不变。原生修复前两次仅SKTransactionUpdatesLastChecked系统检查时间变化，QA职位和六份文档均保持，未查询商品、购买或注入会员。桌面坐标操作报告noWindowsAvailable，原生AX滚动和索引按钮可用；英文职位表单/结果说明及真实日期改期未在手动检查中到达，仍待独立补验。

旧567创建失败、三页原生审计0/3和16条发现、StoreKit与通知直达边界均保留。仅指定worktree与PR117 draft，无worker/queue/app-server、merge/release；原checkout、批准Logo、原始备份和无关未跟踪文件保持。
