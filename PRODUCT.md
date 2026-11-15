# JobPal 产品背景

<!-- impeccable:product-schema 1 -->

## Platform

web

## Product Purpose

JobPal 将分散的职位机会与求职管理集中到同一个入口。现有网页提供职位发现、收藏、投递跟进、面试安排、职业档案、简历准备和 JoJo AI 协助。

## Users

用户已明确：核心人群为刚毕业大学生，以及有 0～5 年工作经验的求职者。界面要便于轻松发现岗位、准备材料和推进下一步，避免过重的专业后台感。

## Operating Context

用户可以在网页搜索职位和企业；登录后管理个人求职资料、收藏与记录，并使用 AI。首页提供现有 iPhone App 的下载入口。

## Capabilities and Constraints

- 代码中的网页入口为 `/`、`/jobs`、`/login`；`/jobs` 内含多个 hash 页面和弹窗。
- 当前页面包含企业详情、职位搜索/详情、JoJo AI、JoJo 记忆、收藏、会员、账户、投递跟踪、职业档案、简历库/编辑器、面试日历。
- 现有技术为 FastAPI 提供 HTML，页面样式与脚本主要集中在 `JobPal-backend/app/web/jobs.html`。本轮不决定未来技术迁移。
- 用户于本轮明确允许调整页面结构和功能入口。
- 用户已批准 Web B「蓝色出发站」并允许实施，本地网页已开始应用该方向；iOS 3 仅形成设计文档，不包含 iOS 界面实施。
- 现有会员页使用闲鱼购买会员码并返回兑换；未经确认不改变支付渠道、价格与会员权益。

## Brand Commitments

保留 JobPal 名称及其蓝色主色系；JoJo 为现有 AI 助手名称。用户已批准原创 JoJo 小蓝鸟方向，Web 本地页面已引用相应素材。现有 JobPal 标识继续保留，资产位于 `JobPal-backend/app/web/assets/`；这不代表线上部署已验证。

用户提供 RemoteCN 截图作为参考：偏好简约干净或年轻化的公开求职网站体验。上一轮专业工作台、绿色及深色方向已被否定，后续不再作为默认方案。

## Evidence on Hand

- `JobPal-backend/app/main.py`：网页入口与首页渲染。
- `JobPal-backend/app/web/jobs.html`：现有页面结构、功能、文案和资产引用。
- `JobPal-backend/app/web/login.html`：独立登录页面。
- `JobPal-backend/README.md`：后端与公开网页说明。
- 本轮线上网站与浏览器访问超时，尚未验证线上部署与本地代码完全一致。
- 概念图内的职位、数量、用户资料只可作为示意，不代表真实用户数据、合作客户或效果承诺。

## Product Principles

- 让发现职位、判断机会、准备材料和跟进进度形成连贯路径。
- 区分公开发现体验与登录后的个人工作空间。
- 保留真实功能、事实与品牌名称；网页结构和入口调整已获用户批准，具体实现以代码与验证证据为准。
- Web B 已经用户选择并进入实施；iOS 3 保持文档阶段，不把概念图或本地实现视作已上线功能。
