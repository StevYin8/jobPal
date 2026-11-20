# 核心视觉矩阵

生产源码：`e74734b753b4801aa897616e7da0b66e6f5738a3`。自动化8格通过；人工检查仍有SE空态按钮下缘叠浮动Tab的问题，不能将其称为完整视觉验收通过。

| 设备 | 场景 | 自动化 | 秒 |
|---|---|---|---|
| regular | DarkDefault | Passed | 276.6 |
| regular | DarkMaximumText | Passed | 373.5 |
| regular | LightDefault | Passed | 231.4 |
| regular | LightMaximumText | Passed | 428.4 |
| se | DarkDefault | Passed | 237.7 |
| se | DarkMaximumText | Passed | 446.2 |
| se | LightDefault | Passed | 268.5 |
| se | LightMaximumText | Passed | 422.5 |

132张核心原始PNG分别位于 `screenshots/regular/`、`screenshots/se/`。八张联系表位于 `contact-sheets/`；仅用于浏览索引，原始PNG及对应hash保留。人工发现及未验收范围见 `visual-review-notes.json`。

新邮件默认字号和SE最大字号的补测单独记录，不把重复执行加到177个全量唯一测试数中。完整VoiceOver手势、真机和真实邮箱账号不在本阶段已验证声明内。
