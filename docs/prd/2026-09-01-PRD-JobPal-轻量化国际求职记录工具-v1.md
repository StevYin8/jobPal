# JobPal 轻量化国际求职记录工具 v1.0 PRD

> 文档日期：2026-09-01  
> 文档状态：APPROVED WITH GATES v2（邮箱能力统一为服务商直连；仍需通过文末外部发布门）  
> 适用平台：iOS / iPadOS（首发以 iPhone 为主）  
> 当前版本基线：JobPal iOS 1.4.6  
> 目标版本代号：JobPal Tracker 2.0  
> 产品负责人：Stev  
> 核心原则：保留原 App 的页面、配色、字体、卡片、间距和交互风格；功能未变化的区域不得重做，只修改被下线、替换或新增功能对应的界面。

---

## 1. 产品结论

JobPal 从“职位推荐 + AI 求职助手 + 求职记录”的综合产品，收缩为一个国际化、隐私优先的 iOS 求职记录工具：

> **Your job applications, organized from your inbox.**  
> 从投递到 Offer，把散落在邮箱和网页里的求职进度整理清楚。

产品只解决三个高频问题：

1. 快速记录自己投递过什么职位；
2. 自动发现邮箱中的投递确认、笔试、面试、Offer、拒信等进度变化；
3. 随时知道每个职位“现在到哪一步、下一步要做什么”。

邮箱能力统一采用服务商直连：Gmail/Outlook 通过官方 OAuth API，QQ/163 通过客户端授权码和只读 IMAPS；不读取 iOS 系统“邮件”App 的本地内容。

AI 不再作为独立卖点或独立页面存在。若未来使用模型，也只能作为用户不可感知的解析能力，必须服从“准确、可确认、低成本、隐私优先”四个条件。

---

## 2. 背景与问题

### 2.1 当前产品问题

现有 JobPal 同时承担职位发现、职位推荐、AI 对话、简历分析、求职记录、考试模式、数据同步等多条产品线，导致：

- 运营依赖职位数据源，职位失效、重复、地区覆盖不均会持续损害信任；
- AI 功能效果不稳定、成本和维护工作不可控；
- 用户仍需跳转招聘网站、注册并手动投递，产品没有消除核心摩擦；
- 价值主张不聚焦，用户难以形成稳定使用习惯；
- 对小团队而言，爬虫、后端、推荐和 AI 都是长期维护负担。

### 2.2 用户真实任务

高频投递用户往往通过公司官网、ATS、招聘平台、内推链接等多个渠道投递。投递完成后，进度更新散落在 Gmail、Outlook、QQ 邮箱、163 邮箱、短信、日历和网页中。用户通常使用表格、备忘录或记忆维护记录，但这些方案需要持续手动更新，投递越多越容易失真。

用户真正雇佣 JobPal 完成的任务是：

> “我不想维护一张求职表，但我需要在面试或收到邮件时，立刻知道这是什么职位、之前发生过什么、下一步要做什么。”

### 2.3 市场判断

求职记录需求真实存在，但基础 tracker 已高度商品化：Teal 提供免费的无限职位跟踪，Simplify 承诺 tracker 与自动保存免费，Huntr 免费版可跟踪最多 100 个职位。因此，“手动看板”本身不构成足够强的付费理由。

邮箱自动整理是可付费的差异点。iOS 产品 Prowl 已用 Gmail/Outlook 自动同步、时间线和提醒进行订阅收费，说明用户愿意为“少维护”而非“更多 AI 功能”付费。但该赛道仍是小型垂直市场，不能据此假设存在大规模自然流量。

本产品的合理目标是：先成为一个可持续的小型付费工具；若高频求职者的留存、邮箱连接率和付费转化验证良好，再扩大投入。

### 2.4 品牌风险

“JobPal”在国际市场存在显著重名风险：已有同名招聘技术品牌、同名求职产品 `jobpal.online`，且公开商标数据库中存在就业软件相关的 `JOBPAL` 记录。

因此：

- 本 PRD 暂以 JobPal 作为项目工作名；
- 国际上架前必须完成目标国家/地区的商标与 App Store 名称检索；
- 建议准备新品牌名，不得在未核验前扩大国际营销投入；
- 本文只提示产品与商业风险，不构成法律意见。

---

## 3. 目标用户与使用场景

### 3.1 核心用户

首要用户：

- 使用 iPhone；
- 每月投递 20 个以上职位；
- 主要通过公司官网、ATS 或多个招聘平台投递；
- 使用 Gmail、Outlook、QQ 邮箱或 163 邮箱接收招聘邮件；
- 需要同时管理多个公司和多个职位；
- 愿意为节省整理时间、避免错过面试和截止日期一次性付费。

次要用户：

- 应届生、留学生和跨国求职者；
- 需要中英文界面或不同招聘流程模板；
- 只需要手动记录和本地提醒，不愿连接邮箱。

### 3.2 非目标用户

- 只投递 1–3 个职位、没有记录压力的低频用户；
- 主要需求是海量职位推荐或一键自动投递的用户；
- 招聘方、猎头、企业 ATS 用户；
- 需要多人协作或企业 CRM 的团队。

### 3.3 核心场景

1. 用户在 Safari 或招聘 App 完成投递后，通过系统分享将职位页面发送到 JobPal；
2. 用户打开 JobPal，应用从已直连的 Gmail、Outlook、QQ 邮箱或 163 邮箱同步最近邮件，发现一封投递确认并生成待确认记录；
3. 同一公司多个职位同时推进时，应用依据职位 ID、链接、公司和岗位名称匹配正确记录；
4. 用户收到笔试或面试邀请，确认后自动添加进度事件、下一步任务和本地提醒；
5. 面试前，用户打开职位详情即可看到职位描述快照、所用简历版本、联系人、历史邮件和备注；
6. 用户不连接邮箱，仍能完整使用手动记录、分享导入、日历、统计、归档和数据导出。

---

## 4. 产品目标、非目标与成功指标

### 4.1 v1 产品目标

- 把一次职位记录的核心操作压缩到 10 秒以内；
- 让 Gmail、Outlook、QQ 邮箱和 163 邮箱用户无需维护表格即可获得可靠的申请时间线；
- 让用户在 3 秒内看清职位当前状态和下一步行动；
- 移除职位数据、通用 AI 和自有账号对产品运行的硬依赖；
- 保留现有用户的数据、已购权益和熟悉的视觉体验；
- 建立可一次性付费、低服务器成本、低客服负担的商业模型。

### 4.2 非目标

v1 明确不做：

- 职位搜索、职位推荐、职位爬虫和职位信息运营；
- 一键批量投递、代投、自动填写任意招聘网站表单；
- 独立 AI 对话、职业规划聊天、AI 面试陪练；
- MBTI、职业人格测试和重内容社区；
- 自动读取 iPhone 全部短信或 iMessage；
- 读取、扫描或复用 iOS 系统“邮件”App 的账号、本地数据库或凭据；
- 依赖后端常驻任务的实时邮箱推送；
- 招聘方管理、团队协作或企业版；
- Android、HarmonyOS 与 Web 端的同步重构。

### 4.3 北极星指标

**每周被用户确认或手动创建的有效申请事件数。**

该指标同时反映记录需求、导入准确性和持续使用，不以“AI 调用次数”或“浏览职位数”作为成功标准。

### 4.4 首发验证指标

| 指标 | 定义 | v1 目标 |
|---|---|---:|
| 首次价值达成率 | 安装后 24 小时内完成第一条有效职位记录 | ≥ 55% |
| 分享导入完成率 | 打开导入确认页后成功保存 | ≥ 80% |
| 邮箱连接率 | 活跃用户中至少连接一个邮箱 | ≥ 25% |
| 邮件分类 Macro Precision / Recall | 按 provider × 语言 × 事件类型分层标注 | Precision ≥ 92%，Recall ≥ 85% |
| 高置信度职位匹配 Precision | 正确职位建议 / 所有高置信度职位建议 | ≥ 99.5% |
| 待确认处理率 | 7 天内被接受、修改或忽略的候选更新 | ≥ 70% |
| D7 留存 | 首次创建记录用户的第 7 天留存 | ≥ 25% |
| 付费转化 | 达到 Pro 提示条件用户中的购买率 | ≥ 4% |
| 支持负担 | 每 100 个邮箱连接用户/月的人工支持工单 | < 5 |

指标为产品验证门槛，不代表已证明市场规模。

指标按发布拆分：Release A 只考核首次价值、分享导入、D7 和迁移/支持负担；邮箱连接、邮件准确率和邮箱付费转化从 Release B 开始计算，不用 Release A 的缺失值判失败。

性能口径：

- “10 秒记录”指 iPhone 13 或以上、App 已安装且无冷启动、URL/文本已进入 Share Extension 后，从 JobPal 分享界面首次可交互到保存成功的 P90；不包含来源网页加载时间、OAuth 或网络抓取；
- 另记录真实端到端 P90：从用户在来源 App 点开系统分享面板，到该记录在 JobPal 主 App 确认保存，目标 ≤ 25 秒；用户主动补充长文本的时间单独标记；
- “3 秒看清下一步”通过可用性测试衡量：用户从已加载的首页开始，在不接受讲解的情况下指出指定职位状态与下一步，中位完成时间 ≤ 3 秒、成功率 ≥ 80%。

---

## 5. 不可违反的视觉与改版原则

### 5.1 视觉基线

继续使用现有 App 已形成的视觉语言：

- 浅色模式保留 `#F7F7F7` 页面背景、白色卡片及当前生产构建的语义强调色；部分现有组件使用 `#007AFF`，不得把它强行推广为所有页面的新统一色；
- 保留现有深色模式适配；
- 保留系统字体、现有字号层级、圆角卡片、阴影、分组列表、状态色和 SF Symbols；
- 保留现有导航栏、Sheet、表单控件、空状态、加载状态和按钮样式；
- 以**线上 App Store 1.4.6 构建**为第一视觉基线，以该构建对应的源代码 token 为第二基线；当前工作区中的未发布改动不能自动覆盖线上基线。

视觉参考：

- `artifacts/appstore_jobpal_20260520_clean/preview_contact_sheet.jpg`
- `artifacts/appstore_jobpal_20260521_premium/preview_contact_sheet.jpg`
- `JobPal-Ios/JobPal/Views/`

现有实现同时存在标准模式 Tab 使用 `.primary`、其他组件使用 `#007AFF`、公考模式使用 `#0088FF` 的情况。轻量化版本不趁机统一或替换这些颜色：保留页面继续使用原 token；新增组件只引用现有语义 token，不写新的品牌色十六进制值。公考模式下线时只移除其专属颜色使用范围。

视觉回归固定环境：线上 1.4.6、iOS 18.0、iPhone 15（393×852 pt）、系统默认字号，分别记录浅色/深色和英文/简体中文。使用相同 snapshot 工具、字体和 locale 对比；未被需求标记的区域目标为零像素差异，系统抗锯齿等已知噪点通过固定 mask 排除，超过 0.1% 的非 mask 像素差异必须人工审核并在 PR 中说明。

### 5.2 最小改动规则

1. **功能保留：** 原页面层级、布局、颜色、组件与交互不变，只处理必要的文案和数据兼容；
2. **功能下线：** 仅移除对应入口、Tab 或区块，不顺带重做相邻页面；
3. **功能替换：** 优先复用原页面容器、卡片和表单组件；
4. **功能新增：** 从现有设计系统中组合，不引入第二套色板、字体、图标风格或全新导航范式；
5. **状态扩展：** 旧状态颜色保持不变，新状态从现有状态色家族中扩展；
6. **存量用户：** 升级后能找到原记录、日历、统计、简历、归档、语言、主题和购买恢复入口；
7. **禁止项：** 不进行首页大改版、不改品牌主色、不重画全部卡片、不用 AI 生成式视觉替换现有产品风格。

---

## 6. 信息架构与功能调整总表

### 6.1 主导航

目标主 Tab 为：

1. 首页（保留）；
2. 数据分析（保留）；
3. 我的（保留）。

“职位发现”和“AI 助手”从主 Tab 下线。TabView 的高度、选中态蓝色、图标大小、标题样式和切换行为保持当前实现，不重做底部导航。

为避免破坏 UI Test、深链和已保存的 Tab 状态，Release A 保留原 tag：Home=`0`、Analytics=`3`、Profile=`4`，不因只剩 3 项而重编号。`NavigationCoordinator`、启动参数和 selected-tab 持久化必须增加旧值迁移：旧值 `1/2` 在启动时映射到 Home，其他未知值也回退到 Home。

日历继续从首页现有入口进入，不新增第四个 Tab。

### 6.2 功能决策矩阵

| 现有模块 | 决策 | 页面改动范围 | 说明 |
|---|---|---|---|
| 首页 / Dashboard | 保留并增强 | 最小 | 保留现有卡片、列表、筛选、搜索和新增按钮；增加同步状态与“待确认更新”卡片 |
| 职位详情 | 保留并增强 | 局部 | 原字段和面试信息保留；新增时间线、来源、下一步与简历版本 |
| 手动新增职位 | 保留 | 最小 | 原表单继续可用；新增“从分享内容预填”与导入确认入口 |
| 日历 | 保留并增强数据 | 视觉不变 | 继续显示面试；把笔试、截止日期、跟进任务作为同风格事件加入 |
| 数据分析 | 保留 | 视觉不变 | 保留图表和漏斗，只适配新状态；移除依赖 AI 的洞察文案 |
| 职位发现 / Explore | 下线 | 移除入口 | 不再运营职位源、推荐与跳转列表 |
| AI 对话 | 下线 | 移除入口 | 不保留独立 AI Tab、通用聊天和调用额度 |
| 公考 / 考试模式 | 下线 | 移除入口 | 与求职记录核心任务无关 |
| Career Profile | 下线 | 移除入口 | 不再作为推荐、AI 或账号资料前置条件 |
| MBTI | 下线 | 移除入口 | 与记录工具价值无关 |
| 简历管理 | 保留并简化 | 局部 | 保留列表、导入、预览、默认、删除；移除 AI 优化，增加版本名称与职位关联 |
| 职位归档 | 保留 | 不改 | 页面与交互保持现状 |
| iCloud 同步 | 保留 | 不改视觉 | 继续作为 Apple 生态跨设备同步方案 |
| JSON 导入导出 | 保留 | 不改视觉 | 基础数据可携带能力不得因付费受限 |
| 自有数据库同步 | 下线 | 移除入口 | 减少后端和账号维护；设置中只保留 iCloud 与本地导入导出 |
| 强制登录 | 下线 | 流程改动 | 完成 onboarding 后直接进入 App，不要求创建 JobPal 账号 |
| 语言 / 主题 / 条款 / 关于 | 保留 | 文案更新 | 页面风格不变；更新产品定位、隐私和支持内容 |
| 会员页 | 保留并替换权益 | 局部 | 保留现有页面视觉；删除 AI/数据库权益，改为自动整理与高级记录权益 |
| 通知设置 | 保留并补全能力 | 局部 | 保留开关样式；实现真实本地通知授权、排程和取消 |

---

## 7. 核心用户流程

### 7.1 首次启动

1. 新用户看到沿用现有版式的 onboarding；
2. 前三页说明：集中记录、自动整理邮箱、提醒下一步；
3. 隐私页明确“默认本地保存、连接邮箱为可选、不会替你发送或删除邮件”；
4. 点击开始后直接进入首页，不出现强制登录；
5. 首页空状态提供三个现有样式按钮：手动添加、从网页分享、连接邮箱；
6. 用户可跳过所有授权，离线使用完整基础记录功能。

### 7.2 从网页或文本快速记录

1. 用户在 Safari、招聘 App 或邮件中点击系统分享；
2. 选择 JobPal；
3. Release A 的 Share Extension 接收 URL、网页标题和选中文本；Release B 再接收图片或 PDF；
4. 应用提取公司、岗位、地点、链接、职位描述和申请日期等候选字段；
5. 展示沿用 `AddJobView` 表单风格的“确认导入”页；
6. 公司和岗位为必填，其余字段可缺省；
7. 用户确认后创建记录；需要补充时进入原手动表单的更多详情区。

### 7.3 邮箱首次连接

1. 用户在“我的 > 邮箱连接”或首页空状态选择 Gmail / Outlook / QQ 邮箱 / 163 邮箱；
2. 页面明确说明“JobPal 直接连接所选邮箱服务商，不读取 iOS 系统‘邮件’App 的账号或本地数据库”；
3. Gmail/Outlook 进入服务商官方 OAuth；QQ/163 引导用户开启 IMAP 并生成客户端授权码；
4. 用户授予只读访问：OAuth token 或客户端授权码只保存在本机 Keychain；
5. Free 体验固定扫描最近 30 天；Pro 默认扫描 90 天，可改为 30 / 180 天；
6. 原始邮件只在本机解析，不上传到 JobPal 自有服务器；
7. 同步结束后展示“发现 X 条可能的求职更新”；
8. 用户逐条或批量确认；低置信度项目必须逐条确认。

### 7.4 日常邮箱同步

1. App 启动、回到前台或用户下拉刷新时进行增量同步；
2. 首页在原卡片风格中展示最近同步时间与状态；
3. 新更新进入“待确认”列表，不直接覆盖用户数据；
4. 用户可接受、修改、忽略或标记“不是求职邮件”；
5. 接受后，更新对应职位状态、时间线、下一步和提醒；
6. 处理完成后卡片收起，首页仍以原职位列表为主体。

### 7.5 查看进度与下一步

1. 用户进入职位详情；
2. 顶部原职位摘要与状态信息保持不变；
3. 新增“下一步”卡片，显示动作、日期、提醒状态；
4. 新增“进度时间线”区块，按时间倒序显示事件；
5. 用户可查看事件来源摘要、修改分类或撤销；
6. 原备注、职位描述、图片、联系方式和面试信息继续存在。

---

## 8. 详细功能需求

### FR-01 无账号基础使用（P0）

- 移除 `MandatoryLoginView` 对主流程的阻断；
- 所有本地记录能力、手动添加、分享导入、日历、基础统计、归档、导出均不依赖 JobPal 账号；
- Apple ID 仅通过 iCloud/StoreKit 系统能力存在，不建立 JobPal 自有用户体系；
- 旧用户已登录状态不影响本地数据读取；退出旧账号不得删除本地记录；
- 旧后端账号与云端数据的迁移必须另行提供一次性导出/合并方案，不能静默丢弃。

### FR-02 Onboarding 替换（P0）

- 保留现有分页结构、背景、插图尺寸、进度点、按钮和转场；
- 将“职位推荐 / AI 助手”相关页面替换为“邮箱自动整理”和“隐私由你控制”；
- 移除 AI 问候、AI 示例数据和强制完善职业资料；
- 已完成 onboarding 的旧用户升级后不重复展示；
- 在“我的 > 使用指南”提供可再次查看的轻量说明。

### FR-03 手动记录兼容（P0）

- `AddJobView` 现有公司、职位、状态、日期、薪资、地点、描述、图片、链接、备注等字段全部保留；
- 原有校验、保存、取消、编辑与会员限制行为仅按本 PRD 权益规则调整；
- 增加“来源”和“使用的简历版本”两个可选字段；
- 用户从导入确认页进入时预填已有字段，不改变原表单布局顺序；
- 编辑旧记录不得要求补填新字段。

### FR-04 Share Extension 快速导入（Release A P0；OCR/PDF 为 Release B P1）

支持输入：

- URL；
- Safari 网页标题与选中文本；
- 普通文本；
- 图片或截图（Release B）；
- PDF 的第一页文本（Release B；无法解析时提示改用文本或手动输入）。

解析规则：

- 优先使用页面结构化元数据、URL 参数、页面标题和选中文本；
- 图片使用 Apple Vision 本地 OCR；Release A 不因 OCR/PDF 未交付而延期；
- v1 不调用远程 LLM；
- 公司、岗位无法可靠识别时保持为空并要求用户填写；
- 不因解析失败阻止用户创建记录；
- 相同 URL、公司 + 岗位 + 申请日期命中时提示可能重复，由用户决定合并或新建。

Share Extension 实现契约：

- 新增独立 Share Extension target 和专用 App Group；
- Extension 不直接访问主 App 的 `UserDefaults.standard`、`DataManager` 或 CloudKit；
- Extension 只把输入复制到 App Group 的加密保护目录，并用临时文件 + 原子 rename 写入队列 manifest；
- 主 App 在启动/回到前台时串行消费队列，再进入导入确认页；
- 单项上限 20 MB，队列上限 50 项，未处理文件 7 天后清理；空间不足时在 Extension 内明确失败，不留下半成品；
- Extension 的可靠完成状态是“已加入 JobPal 待导入队列”；不得把“保存后自动打开主 App 详情”作为验收条件；
- 并发分享、主 App 同时消费、Extension 被系统终止都不得产生损坏 manifest 或重复职位。

### FR-05 导入确认页（P0）

- 使用现有 `AddJobView` 的表单分组、输入框、选择器、主按钮和颜色；
- 默认只展示公司、岗位、地点、来源、URL、申请日期与状态；
- “更多详情”展开后复用原完整字段；
- 对推断字段显示低干扰的“已识别”标记，不用聊天气泡或 AI 渐变；
- 保存前必须由用户确认公司和岗位；
- Extension 完成后停留在来源 App，并提示“已加入 JobPal 待导入”；主 App 下次前台消费队列后展示确认页，不承诺由 Extension 自动打开主 App。

### FR-06 邮箱服务商直连（Release B P0）

- 支持 Gmail、Outlook.com / Microsoft 365、QQ 邮箱和 163 邮箱；
- “直连”指 JobPal 在用户明确授权后连接邮箱服务商服务器，不读取、复用或导入 iOS 系统“邮件”App 的账号凭据、本地数据库或后台状态；即使用户已把同一邮箱添加到 Apple Mail，仍需在 JobPal 内单独授权；
- Gmail scope 固定为 `openid email https://www.googleapis.com/auth/gmail.readonly`；Microsoft scope 固定为 `openid profile email offline_access User.Read Mail.Read`；不得申请发送、写入或 application permission；
- QQ/163 使用 IMAPS 只读直连，用户输入完整邮箱地址和服务商生成的客户端授权码；界面不得要求或引导输入邮箱主登录密码，并要求用户勾选“我已为 JobPal 单独生成客户端授权码”后才能连接。若服务商协议无法区分主密码与授权码，JobPal 不得声称能够技术识别，只能通过流程和文案阻止误用；
- OAuth token 或 IMAP 客户端授权码存储在 Keychain，不写入 UserDefaults、日志或分析事件；
- App 只能读取，不能发送、删除、归档、标记已读或修改用户邮件；
- Release B 首发仅支持连接 1 个邮箱；多账号延期到 Release C，避免首发引入跨账号去重和多游标复杂度；
- 每个账号独立显示邮箱地址、服务商、上次同步时间、错误状态和断开连接；
- 断开连接立即删除本地凭据和同步游标；Gmail/Outlook best-effort 调用服务商撤销授权端点，QQ/163 因无通用远程撤销 API，明确引导用户到邮箱设置中撤销该客户端授权码；已确认生成的职位事件保留，用户可主动删除。

OAuth 安全契约：

- 原生 App 使用 Authorization Code + PKCE，不嵌入 client secret；
- access/refresh token 使用 `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` 的 Keychain 项；
- refresh token rotation 后以原子方式替换旧 token；
- OAuth callback 校验 state、PKCE verifier 和预期 provider；
- 使用 `ASWebAuthenticationSession` 与控制台注册的精确 redirect URI；
- Gmail ID token 必须通过 Google discovery/JWKS 验证签名，并校验 `iss ∈ {accounts.google.com, https://accounts.google.com}`、`aud == Google client ID`、`exp`、`iat`、`nonce`；稳定账号 ID 取验证后的 `sub`；
- Microsoft ID token 必须通过对应 tenant 的 OpenID discovery/JWKS 验证签名，并校验 `iss` 与 discovery metadata 一致、`aud == Microsoft client ID`、`exp`、`iat`、`nonce`；稳定账号 ID 取验证后的 `tid + ":" + oid`，若任一 claim 缺失则连接失败；
- 只允许 provider metadata 声明且 App 白名单接受的签名算法，禁止 `none` 或动态信任 token 自带的任意 key URL；
- 企业 Microsoft 租户禁止用户授权时，显示“组织策略阻止连接”，不误报为密码错误。

QQ/163 IMAP 安全契约：

- Release B 只提供 `qq.com` 与 `163.com` 两个经过验证的服务商预设，不开放任意自定义 IMAP 主机；
- 连接参数以发布时服务商官方配置为准，使用 IMAPS/TLS 和系统证书信任链；不得降级明文、忽略证书错误或允许用户绕过证书校验；
- 客户端授权码使用 `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` 保存；邮箱地址保存在设备受保护存储；
- 建立连接后使用 `EXAMINE` 打开文件夹，使用 `UID SEARCH` 和 `UID FETCH ... BODY.PEEK` 读取；禁止 `SELECT` 写模式、`STORE`、`EXPUNGE`、发送或改变 flags；
- 默认读取 Inbox 与 Spam/Junk 对应文件夹；文件夹不存在时跳过，不将其视为账号失败；
- 授权码失效、IMAP 未开启、服务商风控或登录频率受限必须展示不同错误文案；
- 服务商预设、能力差异和错误映射使用版本化 `ProviderConfig` 随 App 更新，不依赖远程配置服务器；
- QQ/163 的授权引导必须提醒：授权码仍可读取邮箱内容，用户应为 JobPal 单独生成，并可随时在邮箱服务商后台撤销。

### FR-07 前台增量同步（Release B P0）

- 触发时机：冷启动、回到前台、下拉刷新、邮箱设置中的“立即同步”；
- 同步策略：首次按用户选择的时间窗口扫描，之后分别使用 Gmail history、Microsoft delta 或 IMAP UID 游标增量同步；
- v1 不承诺实时到达，不依赖自有服务器或常驻后台任务；
- App 在后台时不显示“正在实时监控邮箱”等误导文案；
- 去重键固定为 `(provider, providerAccountStableID, immutableMessageID)`，不同账号中的相同 ID 不互相覆盖；
- 同步中断可断点续传，不重复创建候选事件；
- 网络不可用时保留本地功能，显示非阻断状态；
- OAuth token 或 IMAP 授权码失效时暂停该账号同步并引导重新授权，不影响其他数据。

Gmail 增量恢复：

- 首次扫描使用明确时间范围和服务商分页；后续保存 `historyId`；
- `history.list` 因游标过期返回 404 时，按该 Pro connection 的 `rebuildLookbackDays`（30/90/180，默认 90）重扫；
- 重扫只重建候选索引，依靠复合去重键和已确认事件的来源摘要去重，不重复创建候选或时间线；
- 429/5xx 使用带抖动的指数退避，前台单次同步最多自动重试 3 次。

Outlook 增量恢复：

- Release B 默认跟踪 Inbox 与 Junk Email 两个 well-known folder；Archive 和自定义文件夹延期到 Release C；
- 每个文件夹独立保存 `deltaLink`，文件夹删除或 deltaLink 失效时只按该 Pro connection 的 `initialLookbackDays` 重建该文件夹索引；
- 所有 message/delta 请求使用 `Prefer: IdType="ImmutableId"`，移动文件夹后仍使用稳定 ID；
- 移出跟踪文件夹不会删除已确认事件；尚未确认的重复候选按 immutable ID 合并；
- 429 遵循 `Retry-After`，5xx 使用带抖动的指数退避，前台单次同步最多自动重试 3 次。

QQ/163 IMAP 增量恢复：

- 每个跟踪文件夹独立保存 `UIDVALIDITY`、`lastSeenUID`，服务商支持 `CONDSTORE/QRESYNC` 时同时保存 `HIGHESTMODSEQ`；
- `UIDVALIDITY` 未变化时只检索高于 `lastSeenUID` 的邮件；同步完整页并成功落地后才提交新游标；
- `UIDVALIDITY` 变化或游标损坏时，按该 Pro connection 的 `initialLookbackDays` 重建该文件夹索引，并通过 `sourceMessageHash` 去重；
- IMAP 邮件优先使用格式有效的 RFC 5322 `Message-ID` 作为跨文件夹稳定键；缺失/无效时回退为 `(normalizedFolder, UIDVALIDITY, UID)`；
- 连接超时、临时服务器错误和服务商频率限制使用带抖动的指数退避，前台单次同步最多自动重试 3 次；认证失败不自动重试，避免触发账号风控；
- Release B 不使用 IMAP IDLE 或后台长连接；只在 App 冷启动、回到前台、下拉刷新和“立即同步”时连接，完成后主动断开。

### FR-08 本地邮件识别（Release B P0）

识别类型：

- 投递确认；
- 在线测评 / 笔试；
- Recruiter Screen / HR 沟通；
- 面试邀请或面试调整；
- 终面；
- Offer；
- 拒绝；
- 撤回 / 职位关闭；
- 其他可能相关邮件。

识别输入仅限完成任务必要的：发件域名、发件人、主题、时间、正文文本和必要的链接。附件默认不下载。

实现优先级：

1. ATS 与招聘域名规则；
2. 中英文关键词与模板规则；
3. 日期、时间、职位 ID、公司与岗位实体提取；
4. 可选的小型端侧模型，仅在规则效果不足且设备支持时评估。

不允许：将邮件正文发送到第三方通用 LLM；以“AI 识别”作为准确性免责；记录完整邮件正文到 analytics 或崩溃日志。

### FR-09 职位匹配与置信度（Release B P0）

匹配优先级：

1. ATS requisition ID / job ID 精确匹配；
2. 已保存申请 URL、ATS 域名和邮件链接匹配；
3. 同一邮箱线程或 message reference；
4. 公司名称 + 岗位名称精确或高相似度匹配；
5. 公司名称 + 时间窗口作为低置信度候选。

关键规则：

- 同一公司存在多个岗位时，不得只按公司名自动关联；
- 拒信、Offer 和撤回属于高风险更新，v1 必须确认后生效；
- 高置信度可以默认选中建议，但仍进入待确认区；
- 中低置信度必须允许选择现有职位、创建新职位或忽略；
- 用户修正结果只用于本机规则改进，除非另行明确同意匿名上传；
- 任何自动建议均可撤销，并保留原事件历史。

### FR-10 待确认更新（Release B P0）

- 首页在现有卡片体系内增加“待确认更新”入口；
- 卡片显示数量、最近更新时间和同步账号，不抢占首页主要职位列表；
- 列表项显示公司、岗位、建议状态、邮件日期、发件人和一行摘要；
- 操作：接受、修改、忽略、不是求职邮件；
- 支持对同类型高置信度记录批量接受，但 Offer、拒绝、撤回不支持批量接受；
- 忽略仅忽略当前消息；“不是求职邮件”可创建本机发件人/模板排除规则；
- 未处理项目不改变职位状态、不创建提醒、不计入统计。

### FR-11 申请事件时间线（Release A P0）

`PendingMailCandidate` 与 `ApplicationEvent` 严格分离：pending / ignored 候选不是事件；只有用户接受、手动创建或系统迁移后才生成 append-only 事件。每个职位的事件至少包含：

- 事件 ID；
- 职位 ID；
- 事件类型；
- 发生时间；
- 来源（manual / share / gmail / outlook / import）；
- 来源外部 ID 的不可逆摘要；
- 置信度；
- 可展示摘要；
- 创建时间；
- `supersedesEventID` 或 `reversesEventID`（仅修正/撤销事件使用）。

事件一经创建不更新、不覆盖。用户“修改”时追加一个 superseding event；用户“撤销接受”时追加 reversal event，再从有效事件投影重新计算职位状态。若原事件生成的 NextAction 未被用户修改且未完成，可一起撤销并取消通知；若用户已经修改/完成，必须单独询问，不得自动覆盖。用户后来手动设置的职位状态具有最高投影优先级，撤销旧邮件事件不得覆盖该人工状态。

“不可变”用于避免无痕覆盖，不高于用户删除权。用户确认删除职位或邮箱派生数据时，可以物理删除相关事件，并通过删除日志完成 iCloud 传播。

### FR-12 状态体系与国际化模板（Release A P0）

默认国际流程：

`Saved → Applied → Assessment → Recruiter Screen → Interview → Final Round → Offer / Rejected / Withdrawn`

中国校招流程：

`意向清单 → 已投递 → 测评/笔试 → 群面 → 一面/二面/终面 → Offer / 已拒绝 / 已撤回`

旧状态迁移：

| 旧状态 | 新基础状态 | 视觉规则 |
|---|---|---|
| wishlist | Saved / 意向清单 | 保留原颜色 |
| applied | Applied / 已投递 | 保留原颜色 |
| interviewing | Interview / 面试中 | 保留原颜色 |
| offer | Offer | 保留原颜色 |
| rejected | Rejected / 已拒绝 | 保留原颜色 |

- 迁移保留原始 raw value 和 migration version，确保 v2 内部迁移可追溯；
- Release A/B 仅提供两套默认模板；自定义阶段延期到 Release C；
- 新阶段使用现有状态色家族，不改变五个旧状态的颜色；
- 数据分析将子阶段归并到 Saved / Applied / Interview / Offer / Closed 大类计算漏斗。

新状态颜色固定映射到现有 token，不新增色值：Saved 使用 wishlist `#FF9500`；Applied 与 Assessment 使用 applied `#5856D6`；Recruiter Screen、Interview、Final Round 与各轮面试使用 interviewing `#007AFF`；Offer 使用 offer `#34C759`；Rejected 使用 rejected `#FF3B30`；Withdrawn 使用现有 secondary/tertiary label 灰色并始终显示文字。该映射只适用于新增状态，不修改旧卡片颜色。

邮件事件到阶段的映射由所选默认模板中的固定映射表决定。例如 `Assessment` 在国际模板映射到 Assessment，在中国校招模板映射到 测评/笔试。Release C 若增加自定义阶段，用户必须为每个系统事件类型选择一个目标阶段；未映射事件只进入时间线，不自动建议改变当前阶段。

### FR-13 下一步行动（Release A P0）

职位可有一个当前“下一步”，包括：

- 在线测评；
- 准备 / 参加面试；
- 提交材料；
- 跟进 Recruiter；
- 回复 Offer；
- 自定义任务。

字段包含标题、可选截止时间、可选时区、提醒时间、完成状态和关联事件。邮件只有模糊日期或没有日期时，可以创建“无截止时间”的 NextAction，但不能创建系统通知；用户补充明确时间后再排程。邮件识别出的日期仅作为建议，确认后才创建。过期任务保留并标记，不自动删除。

### FR-14 本地通知（Release A P0）

- 沿用现有通知设置页面和开关样式；
- 首次创建提醒时再请求系统通知权限，不在冷启动强制申请；
- 支持事件前 1 天、1 小时、自定义时间提醒；
- 修改、完成或删除下一步时同步更新 `UNUserNotificationCenter` 排程；
- 时区改变、夏令时变化后重新校验未来通知；
- 权限关闭时提供跳转系统设置，不反复弹窗；
- 通知正文默认不显示邮件正文，只显示公司、岗位和动作。

### FR-15 职位详情增强（Release A P0）

在不改变原详情页整体结构的前提下新增：

- 下一步卡片；
- 进度时间线；
- 来源与原始职位链接；
- 所用简历版本；
- 职位描述快照时间；
- 邮件来源摘要与“在邮件 App 中查找”的辅助信息。

原职位信息、面试、联系人、备注、图片、薪资、地点、编辑和归档入口保持。

Release A/B 在尚未交付 FR-16 时隐藏“职位描述快照时间”行；不得显示空占位或“即将推出”。

### FR-16 职位描述快照（Release C P1）

- 分享导入时允许保存纯文本职位描述和抓取时间；
- 原网页失效时仍可查看快照；
- 不绕过登录、验证码或付费墙抓取内容；
- 默认不保存完整网页资源、脚本和追踪器；
- 用户可单独删除快照而保留职位记录。

### FR-17 简历版本关联（Release A P0）

- 保留现有简历列表、添加、预览、设为默认和删除交互；
- 移除 AI 优化、AI 解析和职业资料自动回填；
- 简历增加自定义版本名，如 `Product v3`、`中文校招版`；
- 创建或编辑职位时可关联一个简历版本；
- 删除被引用简历前显示影响数量；删除后职位保留“已删除版本”的只读历史标签；
- 分析页可按简历版本计算投递到面试转化，但不进行 AI 评分。

### FR-18 日历与分析兼容（Release A P0；高级维度为 Release C）

日历：

- 页面视觉和导航不变；
- 在现有面试事件基础上增加测评、截止日期和下一步行动；
- 新事件沿用现有颜色、卡片和详情 Sheet。

分析：

- 页面布局、图表样式、时间范围和卡片不变；
- 适配新状态映射和事件数据；
- 删除“AI 洞察”相关标签与生成行为；
- 新增数据必须至少达到 5 个有效样本才展示转化结论，避免误导；
- Release C 可增加“来源”和“简历版本”维度，但不得挤占现有核心图表。

### FR-19 数据、iCloud 与导出（Release A P0）

- 本地数据继续默认可用；
- 保留现有 iCloud 私有数据库同步入口与视觉，但替换其存在覆盖风险的同步内核；
- 移除自有 Database Sync 入口和强制登录依赖；
- JSON 导入/导出对所有用户开放，作为数据可携带和风险兜底；
- 导出包含 Job、Interview、Resume 元数据、新事件、下一步和设置，不包含 OAuth token、IMAP 授权码或完整邮件正文；
- 导入旧版本 JSON 时执行向前迁移；
- 同一数据在本地/iCloud 合并时以稳定 ID、revision、修改时间和 tombstone 处理冲突，不允许“本地无条件覆盖云端”。

#### CloudKit v2 发布契约

当前实现采用 local-wins，并可能把云端存在、本地缺失的数据删除；现有 Job 也缺少可靠 `updatedAt` 与 tombstone。因此该内核不能直接承载 v2 数据模型，必须在 Release A 上架前完成以下迁移：

1. 新建独立 `JobPalV2Zone` 和 v2 record type；v2 客户端不把新字段写回 legacy zone；
2. 首次迁移时暂停所有向外同步，先备份本地数据，再完整下载 legacy zone；
3. 相同 ID 且内容不同、又没有可靠更新时间的记录进入“迁移冲突确认”，不得默认 local-wins 或 cloud-wins；
4. 合并结果写入 v2 zone，所有可变实体从此具备 `revision`、`updatedAt` 和 tombstone；
5. 在 v2 zone 写入 migration marker，迁移过程可重复且幂等；
6. v2 只读 legacy zone 用于首次导入。迁移后若检测到旧客户端继续写 legacy zone，提示用户更新其他设备，并把变化作为可审阅的“旧设备变更”导入，不静默覆盖 v2；
7. 发布前先上线兼容提示版本，告知使用 iCloud 的用户升级所有设备；
8. 不承诺降级到 1.4.6 后仍能看到 v2 新数据。产品回滚只能回滚到仍理解 v2 zone/schema 的构建。

#### 原子迁移备份

迁移备份必须包含：

- 相关 UserDefaults key 的原始数据；
- 图片、简历与其他用户文件；
- schema manifest、App 版本、迁移版本、文件 hash；
- 本机和 legacy CloudKit 记录清单；
- 当前 entitlement snapshot（不含可复用 token）。

备份先写临时目录，校验 manifest/hash 后原子切换为有效备份。任何一步失败都不得清空当前数组或覆盖原存储；应用进入恢复页，允许重试和导出诊断。

#### 导出设置白名单

只导出：语言、主题、流程模板、通知偏好和不含隐私内容的显示设置。不得导出 OAuth token、IMAP 授权码、Keychain reference、同步游标、邮件候选、发件人排除规则、通知 ID、购买缓存、诊断日志或临时文件。

### FR-20 删除、隐私与断开连接（Release A/B P0）

- “我的 > 邮箱连接”支持单账号断开；
- “我的 > 数据管理”支持删除本机所有求职数据；
- 若启用 iCloud，删除前明确说明本机删除与 iCloud 删除的范围；
- 邮箱断开后清除 token、游标、未确认候选和本地排除规则，已确认事件默认保留；
- 用户可选择同时删除由该邮箱导入的已确认事件，执行前展示数量；
- 隐私政策必须列明读取字段、处理位置、保留周期、撤销方式和第三方服务商。

删除事务边界：

- 单条或批量删除先写入持久化 `DeletionOperation` journal 并在 UI 中立即隐藏目标；
- 本机实体、文件、事件、NextAction 和通知在同一删除操作中处理；
- iCloud 使用 tombstone 传播删除；离线或 CloudKit 失败时显示“云端删除待完成”，后台/下次前台继续重试；
- 在云端确认前不清除 deletion journal；连续失败时允许用户导出诊断或取消尚未提交的删除；
- 删除某邮箱派生事件后重新投影职位状态与统计，但不改变用户后来手动设置的状态；
- “删除本机所有数据”与“同时删除 iCloud 数据”是两个明确选项；前者不得假装已经删除云端；
- 完成邮箱断开后，本地 OAuth token 或 IMAP 授权码必须已经清除；Gmail/Outlook provider revoke 失败状态可见，QQ/163 显示“本机已断开，建议到邮箱后台撤销授权码”。

### FR-21 多语言、地区与时区（Release A P0）

- 首发完整支持英文与简体中文；
- 所有新增字符串进入现有 `.strings` 本地化体系，不在 SwiftUI 中硬编码；
- 日期、时间、数字、货币、薪资周期和周起始日按系统地区格式化；
- 邮件规则首发覆盖英文和简体中文常见模板；
- 状态模板按语言/地区推荐，但用户选择优先于系统地区；
- 邮件中的时区若明确则保留，否则使用设备当前时区并要求确认；
- 以后增加语言不得改变数据模型 raw value。

### FR-22 离线、空状态与错误处理（Release A/B P0）

- 无网络时，手动记录、查看、编辑、日历、通知和本地分析正常工作；
- 邮箱同步失败只影响对应账号，不阻断首页；
- 错误文案使用现有提示组件，必须告诉用户“发生什么、数据是否安全、下一步怎么做”；
- 解析失败提供手动创建，不出现空白页；
- 所有加载状态可取消，App 被系统终止后可恢复；
- 不在 UI 中展示 OAuth/IMAP 原始错误码、服务器响应、原始邮件正文或内部规则名称。

---

## 9. 页面级改动说明

### 9.1 Root / Onboarding

**保留：** 当前 onboarding 容器、分页、配色、按钮和动效。  
**修改：** 替换 AI/推荐内容；最终按钮直接进入主界面。  
**移除：** 强制登录页、AI 问候、职业资料前置步骤。  
**不得改：** 已完成 onboarding 用户的启动体验、主题系统、Launch Screen。

### 9.2 MainTabView

**保留：** TabView 组件、蓝色选中态、图标与文字布局。  
**修改：** 从 5 个 Tab 收缩为首页、数据分析、我的 3 个 Tab。  
**移除：** Explore 与 AI Tab。  
**不得改：** 三个保留 Tab 内原有导航栈和返回行为。

### 9.3 DashboardView

**保留：** 顶部信息、搜索、状态筛选、职位卡片、添加按钮、归档/日历入口。  
**新增：** 邮箱同步状态、待确认更新入口；空状态增加分享和连接邮箱提示。  
**规则：** 待确认卡片位于现有顶部摘要与职位列表之间，使用现有卡片圆角、内边距、阴影与蓝色主按钮；无待确认更新时不占位。  
**不得改：** 已有职位卡片的信息密度和手势。

### 9.4 AddJobView / Import Review

**保留：** 手动新增表单的所有原字段、分组和按钮。  
**新增：** 轻量确认层，复用原表单样式；来源、简历版本字段。  
**不得改：** 原有用户从首页点击“+”进入的手动添加路径。

### 9.5 JobDetailView

**保留：** 原详情摘要、信息区、面试区、备注、图片、联系人和操作入口。  
**新增顺序：** 下一步 → 进度时间线 → 来源/简历版本，插入到职位摘要之后、长文本详情之前。  
**规则：** 新区块使用现有 Section/Header/Card 组件，不把详情页改成聊天或看板。

### 9.6 CalendarView

**保留：** 全部页面结构与视觉。  
**修改：** 数据源扩展到 Assessment、Deadline、Next Action。  
**规则：** 同日多事件按时间排序，无时间的全天事件置顶。

### 9.7 AnalyticsViewNew

**保留：** 页面布局、图表、筛选和颜色体系。  
**修改：** 新状态归类、事件口径、简历版本维度；移除 AI 洞察。  
**规则：** 历史版本统计在迁移前后应保持大类数值一致。

### 9.8 ProfileView

**保留：** 页面标题、个人信息外壳、分组卡片、语言、外观、归档、数据管理、会员、条款、隐私、关于。  
**移除：** Career Profile、MBTI、AI 相关入口、Database Sync。  
**新增：** “邮箱连接”入口；进入后用现有分组列表样式展示 Gmail、Outlook、QQ 邮箱、163 邮箱四个直连选项，以及已连接账号的同步状态和断开入口；必要时把“个人信息”弱化为本地显示名，不要求账号。  
**邮箱页规则：** OAuth 与 IMAP 的差异只出现在授权说明和操作步骤中，不为四家服务商设计四套页面；服务商标识只能出现在现有 leading icon 容器内，页面背景、导航、列表行、按钮和提示组件继续使用现有样式。  
**规则：** 不因入口减少而重新设计整个页面；只允许删除对应 row/section 后由现有 Stack/List 产生自然回流，不主动修改其余分组顺序、固定间距或卡片样式。

### 9.9 ResumeManagementView

**保留：** 列表、空状态、添加、预览、默认、删除的视觉与交互。  
**移除：** AI 优化和 AI 解析。  
**新增：** 版本名、关联职位数、最近使用时间。  
**规则：** 列表行高度与视觉尽量不变，新增信息使用现有 secondary text。

### 9.10 SubscriptionUpgradeView

**保留：** 页面布局、卡片、购买按钮、恢复购买、条款与 StoreKit 交互风格。  
**修改：** 权益对比与价格展示。  
**移除：** AI 调用、AI 高级功能、自有数据库同步等权益文案。  
**新增：** Release B 上线时只展示已经通过独立 feature flag 正式开放的邮箱服务商、单邮箱自动整理、无限职位和多个简历版本；多邮箱、自定义流程或尚未通过发布门的 provider 不得用“即将推出”占位收费。

---

## 10. 数据模型

### 10.1 Application（由现有 Job 演进）

保留现有 `Job` ID 和全部字段。以下业务字段可选：

- `workflowTemplateID`
- `detailedStage`
- `sourceType`
- `sourceURL`
- `externalJobID`
- `resumeVersionID`
- `jobDescriptionSnapshot`
- `snapshotCapturedAt`
- `nextActionID`
- `migrationVersion`

不得通过新建另一套职位表导致旧数据复制、ID 变化或关联失效。

所有 v2 可同步实体（Application、Interview、ResumeVersion、NextAction）必须包含 §10.7 的同步元数据；这些字段在 v2 中不是 optional。

### 10.2 ApplicationEvent

- `id: UUID`
- `applicationID: UUID`
- `eventType: String`
- `occurredAt: Date`
- `stageEffectiveAt: Date?`
- `sourceType: String`
- `sourceLineageID: UUID?`
- `sourceMessageHash: String?`
- `summary: String?`
- `confidence: Double?`
- `supersedesEventID: UUID?`
- `reversesEventID: UUID?`
- `createdAt`

`eventType` 只能取：`saved`、`applied`、`assessment`、`recruiterScreen`、`interview`、`finalRound`、`offer`、`rejected`、`withdrawn`、`interviewRescheduled`、`note`、`manualStageSet`、`nextActionCreated`、`nextActionCompleted`、`migration`。未知值保留但不改变投影。

`ApplicationEvent` 是 append-only；pending/ignored 状态只属于 `PendingMailCandidate`。`sourceLineageID` 是随机 UUID，用于断开邮箱后继续识别和删除其派生事件；它不等于邮箱地址或 provider account ID，断开后仍可保留。

事件同步使用不可变记录，而不是 §10.7 的可变实体 envelope。每个事件额外包含：`schemaVersion`、`creationMutationID: UUID`、`createdByDeviceID: UUID`、`payloadHash: String`。同一 event ID + creationMutationID + payloadHash 为同一事件；同一 event ID 出现不同 creationMutationID/payloadHash 时进入 `SyncConflict`，不覆盖。

事件删除使用永久 `EventTombstone`：`eventID`、`creationMutationID`、`deletionMutationID`、`deletedAt`、`deletedByDeviceID`、`schemaVersion`。任一端看到匹配 event ID 的有效 tombstone 后都不再投影或重新上传该事件；恢复必须创建新 event ID。`DeletionOperation.targetRefs` 对可变实体使用 `{entityID, expectedRevision, expectedMutationID}`，对事件使用 `{eventID, expectedCreationMutationID}`。

确定性事件 reducer：

1. `supersedesEventID` / `reversesEventID` 必须指向同一 Application 中已存在的更早事件；缺目标、跨职位或形成环的事件进入 quarantine，不参与状态/统计/通知；
2. reversal 使目标及其 supersede 链当前 head 失效；多次 reversal 仍只产生一次失效效果；
3. 同一原事件存在多个有效修正时，以 `(createdAt, eventID lexical ascending)` 排序的最后一个作为 active head；旧值不删除；
4. 参与阶段投影的 active head 必须有 `stageEffectiveAt`。手动修改使用用户操作时间，邮箱事件使用用户接受时间，迁移事件使用迁移时间；原邮件日期只放在 `occurredAt`；
5. 当前阶段按 `(stageEffectiveAt, sourcePriority, createdAt, eventID)` 取最后一项，其中 `manual=2`、`confirmedMail=1`、`migration=0`；因此同一时刻人工选择优先，但更晚确认的真实进度仍可推进；
6. 统计使用 `occurredAt`，当前 UI 状态使用 reducer 结果；所有端必须共享同一 reducer 实现与测试 fixture；
7. 撤销后重新运行 reducer；只自动撤销未被用户修改/完成且 `sourceEventID` 精确匹配的 NextAction/通知。

### 10.3 NextAction

- `id: UUID`
- `applicationID: UUID`
- `title: String`
- `dueAt: Date?`
- `timeZoneIdentifier: String?`（仅 dueAt 非空时使用）
- `reminderOffsetsSeconds: [Int]`（dueAt 为空时必须为空）
- `notificationIDs: [String]`
- `isCompleted: Bool`
- `completedAt: Date?`
- `sourceEventID: UUID?`
- §10.7 同步元数据

### 10.4 MailConnection 与游标（仅设备本地，不进入 iCloud/JSON 导出）

- `id: UUID`
- `provider: gmail / microsoft / qq / netease163`
- `displayEmail: String`
- `providerAccountStableID: String`（Gmail 使用已验证 ID token 的 `sub`；Microsoft 使用已验证 token 的 `tid + ":" + oid`；QQ/163 使用 NFKC 规范化并按 Unicode lowercase 处理的完整邮箱地址）
- `sourceLineageID: UUID`（随机生成，可写入确认事件）
- `credentialKind: oauth / imapAuthorizationCode`
- `keychainCredentialReference: String`
- `initialLookbackDays: 30 / 90 / 180`
- `lastSyncAt: Date?`
- `lastSyncResult: idle / syncing / success / pausedForPaywall / needsReauth / failed`
- `ruleVersion: String`
- `isPaused: Bool`

Gmail cursor：`historyID: String?`、`lastFullScanAt: Date?`、`rebuildLookbackDays: Int`。  
Outlook cursor：`folderCursors: [FolderCursor]`，其中 `FolderCursor` 包含 `folderStableID`、`wellKnownName`、`deltaLink`、`lastRebuildAt`。Inbox/Junk 各自维护。
QQ/163 IMAP cursor：`folderCursors: [IMAPFolderCursor]`，其中 `IMAPFolderCursor` 包含 `normalizedFolder`、`uidValidity`、`lastSeenUID`、`highestModSequence?`、`lastRebuildAt`。Inbox 与服务商映射出的 Spam/Junk 各自维护。

OAuth token、IMAP 授权码、稳定账号 ID、display email、cursor 和候选均只保存在本机受保护存储；它们不通过 iCloud 跨设备同步。另一台设备连接同一邮箱时建立独立 connection/cursor，但已确认事件通过复合 hash 去重。

#### 10.4.1 ProviderConfig（随 App 发布，只读）

- `provider`
- `configVersion`
- `authType: oauth / imapAuthorizationCode`
- `imapHost / imapPort?`
- `requiresTLS: true`
- `allowedEmailDomains`
- `inboxFolderAliases / junkFolderAliases`
- `supportedCapabilities`
- `authorizationHelpURL`
- `accountSecurityURL`

Gmail/Microsoft 的 API endpoint 与 OAuth metadata 仍以官方 discovery 为准；QQ/163 使用 App 内置 ProviderConfig。配置中不得出现 SMTP 参数、用户凭据或允许关闭 TLS 的开关。每次上架构建都用真实账号验证 configVersion，并在诊断信息中只记录 provider/configVersion，不记录账号。

### 10.5 PendingMailCandidate

- `id: UUID`
- `mailConnectionID: UUID`
- `sourceLineageID: UUID`
- `provider: gmail / microsoft / qq / netease163`
- `immutableMessageID: String`（仅设备本地）
- `sourceMessageHash: String`
- `receivedAt: Date`
- `senderDisplay: String?`
- `subjectDisplay: String?`
- `summary: String?`
- `suggestedEventType: String?`
- `suggestedApplicationID: UUID?`
- `suggestedCompany / suggestedPosition: String?`
- `suggestedOccurredAt / suggestedDueAt: Date?`
- `classificationConfidence / matchConfidence: Double?`
- `state: pending / ignored / notJobMail`
- `ruleVersion: String`
- `createdAt / expiresAt: Date`

候选只保留展示和匹配所需的结构化字段，不持久化完整 HTML 正文。处理或过期后删除，默认保留 30 天，用户可立即清除。一旦 accepted，则生成新的 ApplicationEvent 并删除候选显示摘要；ignored/notJobMail 不生成事件。

`sourceMessageHash` 不使用 JSON 序列化。canonical bytes 固定为：版本字节 `0x01`，随后依次拼接 provider、providerAccountStableID、immutableMessageID 三段；每段编码为 `UInt32 big-endian byteLength + UTF-8 bytes`。provider 规范为小写 ASCII 的 `gmail`、`microsoft`、`qq` 或 `netease163`，另外两段使用 §10.4 和下述稳定键规则。Gmail/Outlook 使用官方 immutable message ID；QQ/163 若存在格式有效的 RFC 5322 `Message-ID`，使用去除首尾空白后的原始值，否则使用 `normalizedFolder + ":" + UIDVALIDITY + ":" + UID`。摘要算法固定 SHA-256、小写 hex。同步到 iCloud 的只有 hash 和随机 `sourceLineageID`，不含原始 account/message ID。该算法必须有跨 provider golden-vector 单元测试。

### 10.6 ResumeVersion

在现有 Resume 模型上新增：

- `versionName`
- `languageCode`
- `createdAt / updatedAt`
- `fileFingerprint`
- `isDefault`

### 10.7 v2 同步元数据与确定性合并

每个可同步可变实体必须包含：

- `schemaVersion: Int`（必填）
- `revision: UInt64`（必填，新建为 1，每次逻辑修改 +1）
- `baseRevision: UInt64?`（本次修改基于的已知 revision）
- `baseMutationID: UUID?`（本次修改直接基于的 mutation；与 baseRevision 成对出现）
- `basePayloadHash: String?`（父 payload 的 SHA-256；与 baseMutationID 一起验证祖先关系）
- `mutationID: UUID`（必填，每次逻辑修改生成新值）
- `modifiedByDeviceID: UUID`（必填，本安装稳定 ID）
- `updatedAt: Date`（必填）
- `deletedAt: Date?`
- `payloadHash: String`（必填，canonical payload SHA-256）

CloudKit 保存使用 `ifServerRecordUnchanged`。遇到 `serverRecordChanged` 时获取 server/client/ancestor 三份数据并按下表处理：

| 条件 | 结果 |
|---|---|
| mutationID 与 payloadHash 相同 | 同一修改，no-op |
| 一方是另一方明确后继（baseRevision、baseMutationID、basePayloadHash 同时指向对方） | revision 更高的后继胜出 |
| 任一方为 tombstone | 删除胜出；并发 update 快照进入本机恢复区，不重新上传 |
| revision 相同但 mutationID 不同 | 并发冲突；两份都保存为 `SyncConflict`，同步 canonical 暂定值按 mutationID 字典序取最后一项，UI 要求用户选择/合并 |
| revision 不同但无法证明祖先关系 | 并发冲突；两份都保存，canonical 暂定值按 `(revision, updatedAt, mutationID)` 取最后一项 |
| 用户解决 SyncConflict | 从两份 payload 生成新 mutation，revision=`max(revisions)+1`，再次条件保存 |

只凭 revision 相邻不得判定祖先关系；父 revision 相同但父 mutation/hash 不同必须视为并发分支。`updatedAt` 只用于并发冲突的确定性排序，不作为无冲突的唯一因果依据。所有 tombstone 在 v2 zone 中永久保留，除非用户执行“删除全部 iCloud 数据”；普通更新不得清除 tombstone，恢复已删除条目需创建新 ID，避免离线旧设备复活记录。

### 10.8 DeletionOperation 状态机

- `operationID: UUID`
- `idempotencyKey: UUID`
- `targetRefs: [{entityType, entityID, expectedRevision}]`
- `scope: localOnly / localAndICloud / sourceLineage`
- `state: queued / localStaged / cloudPending / completed / failed / cancelled`
- `createdAt / updatedAt / nextRetryAt: Date?`
- `retryCount: Int`
- `lastErrorCode: String?`（不含用户内容）
- `tombstoneMutationIDs: [UUID]`
- `recoverySnapshotPath: String?`
- `notificationIDs: [String]`

状态迁移：`queued → localStaged → cloudPending → completed`；本地范围为 `queued → localStaged → completed`。目标先移动到受文件保护的本机 recovery snapshot 并从 UI 隐藏，再写 tombstone。`queued/localStaged` 可取消；`cloudPending` 只有在零个 target 被云端确认时可取消。若已部分提交，则必须继续完成删除，之后用户只能以新 ID 恢复，避免多端分裂。取消时恢复 snapshot 并取消 tombstone 重试。云端确认定义为所有 target tombstone 均以匹配 mutationID 保存并重新读取成功。批量删除分块执行并逐 target 记账；重试复用同一 idempotencyKey。完成后清除通知并销毁 recovery snapshot；失败保持 journal 和 snapshot，不丢数据。

---

## 11. 邮箱解析架构与约束

### 11.1 v1 架构

```text
用户在 JobPal 内选择邮箱服务商
          ↓
Gmail / Outlook：官方 OAuth + API
QQ / 163：客户端授权码 + IMAPS
          ↓
App 前台直接连接服务商并增量拉取
          ↓
本机临时读取必要邮件字段
          ↓
规则识别 + 实体提取 + 职位匹配
          ↓
PendingMailCandidate
          ↓ 用户确认
Application + ApplicationEvent + NextAction
          ↓
本地存储 / 用户可选 iCloud 私有库
```

本架构不存在“读取 Apple Mail 本地邮件”的路径。iOS 系统“邮件”App 只作为用户可能同时使用的另一个客户端；它是否已配置同一账号，不影响 JobPal 的连接、授权、游标或断开操作。

隐私表述必须准确区分：**原始邮件正文只在本机内存中处理**；用户确认后生成的公司、岗位、事件摘要、联系人和下一步属于结构化求职记录，若用户开启 iCloud，会同步到其 Apple 私有数据库。因此不得笼统宣传“所有数据只在本机”。

### 11.2 为什么不做实时后台同步

Gmail 的服务端推送依赖 Cloud Pub/Sub 和后端接收端，mailbox watch 至少每 7 天续订一次；Outlook webhook 同样需要公网端点与订阅续期；QQ/163 的 IMAP IDLE 则需要维持长连接，且在 iOS 后台不可靠。iOS 后台执行也不保证实时。

这会重新引入服务器、监控、续期、告警和隐私合规负担，与“低维护的小型工具”目标冲突。因此 v1 采用打开 App/回到前台/下拉刷新时同步，并对用户明确展示最近同步时间。

### 11.3 Gmail 上架前置条件

- Gmail 邮件只读属于敏感/受限数据访问，应按 Google 最新要求完成 OAuth verification；
- 若未来邮件数据经过自有服务器或第三方处理，需重新评估安全审查和合规成本；
- 未完成验证前，Gmail 功能不得作为正式付费承诺；
- 可先通过小规模测试账号验证准确率，正式发布需完成生产 OAuth 配置。

### 11.4 Outlook 权限

使用 Microsoft Graph delegated `Mail.Read`，仅代表已登录用户读取其可访问邮箱。不得申请 application permission、全组织邮箱权限或 `Mail.ReadWrite`。

### 11.5 QQ 邮箱直连

- 用户在 QQ 邮箱服务端开启 IMAP，并为 JobPal 单独生成客户端授权码；
- JobPal 使用完整 QQ 邮箱地址和授权码建立 TLS IMAP 连接；
- 连接测试成功后才保存 Keychain credential；
- 不接收 QQ 登录密码，不接入 QQ/微信社交登录，不要求 JobPal 账号；
- 断开连接会清除本机授权码，但无法代替用户在 QQ 邮箱后台撤销授权码，必须提供跳转/图文指引；
- 上架前以 QQ 邮箱当前官方帮助和真实账号测试确认主机、端口、文件夹名称、频率限制和授权步骤。

### 11.6 163 邮箱直连

- 用户在 163 邮箱服务端开启 IMAP，并为 JobPal 生成客户端授权码；
- JobPal 使用完整 163 邮箱地址和授权码建立 TLS IMAP 连接；
- 连接测试成功后才保存 Keychain credential；
- 不接收 163 登录密码，不接入网易账号登录，不要求 JobPal 账号；
- 断开连接会清除本机授权码，但无法代替用户在 163 邮箱后台撤销授权码，必须提供跳转/图文指引；
- 上架前以 163 邮箱当前官方帮助和真实账号测试确认主机、端口、文件夹名称、频率限制和授权步骤。

### 11.7 为什么不读取 iOS 系统“邮件”App

iOS 没有向普通第三方 App 提供枚举 Apple Mail 账号、读取其本地邮件数据库或复用系统邮箱凭据的公开能力。Share Extension 只能接收用户主动分享且宿主 App 明确提供的文本、链接或附件，不能进行后台批量扫描。

因此：

- 产品文案统一使用“直连邮箱服务商”，不使用“读取本地邮件”“扫描 Apple Mail”等表达；
- 已绑定到 Apple Mail 的 QQ/163/Gmail/Outlook 仍需在 JobPal 中单独连接；
- Apple Mail 分享导入只作为手动兜底，不属于自动邮箱同步；
- 若未来 iOS 平台能力变化，必须另立隐私与技术评审，不能自动扩大权限。

---

## 12. 短信与截图策略

iOS 不向普通 App 提供读取全部短信/iMessage 的能力。IdentityLookup 仅针对未知发送者的 SMS/MMS 过滤，而且扩展不能把消息写入与主 App 共享的容器，无法实现可靠的通用求职短信自动记录。

因此 v1：

- 不宣传“自动读取短信”；
- 支持用户在短信中复制文本后粘贴到 JobPal；
- 支持截图分享至 JobPal，并使用 Apple Vision 本地 OCR；
- 导入后仍进入同一确认页；
- 不申请短信过滤扩展权限；
- 后续仅当 Apple 平台能力变化且隐私、体验可接受时重新评估。

---

## 13. 付费与权益迁移

### 13.1 商业原则

- 用户不应为“记一条职位”或数据可携带付费，而应为“少维护、不错过和高级组织”付费；iCloud 跨设备同步继续作为基础可靠性能力免费提供；
- 不按 AI 次数收费；
- 基础导出和隐私控制不得付费墙；
- 优先一次性买断，降低用户在失业期对持续订阅的抵触；
- 在四家服务商的准确率、OAuth/IMAP 授权流程和断开清理验证前，不以大额营销推动购买。

### 13.2 建议权益

| 能力 | Free | Pro |
|---|---:|---:|
| 活跃职位 | 20（保持现有上限） | 无限 |
| 手动添加 / 编辑 / 归档 | ✓ | ✓ |
| 分享导入 / OCR | ✓ | ✓ |
| 本地通知 | ✓ | ✓ |
| JSON 导入导出 | ✓ | ✓ |
| iCloud 私有同步 | ✓ | ✓ |
| 邮箱直连（Release B） | Gmail/Outlook/QQ/163 四选一；一次性预览最近 30 天、最多 10 条候选，不开启增量游标 | Gmail/Outlook/QQ/163 四选一；首次可选 30/90/180 天并持续增量同步 |
| 简历版本 | 1 个 | 无限 |
| 默认流程模板 | ✓ | ✓ |
| 自定义流程（Release C） | — | ✓ |
| 高级来源/简历转化统计（Release C） | — | ✓ |

保留免费 20 个活跃职位，避免已安装用户升级后权益倒退。升级前已经超过 20 条的 Free 用户可以继续查看、编辑、归档和恢复原记录，但在活跃数回到 20 以下前不能新建；恢复归档若会让活跃数继续增加则提示先归档其他记录。不得锁住或删除其存量数据。

邮箱 Free 是一次性价值预览，不是残缺的持续同步：只扫描最近 30 天，按时间倒序最多生成 10 条候选，不提交 Gmail historyID、Outlook deltaLink 或 IMAP UID cursor，也不在后续启动自动拉取。升级 Pro 后重新按用户选择的 30/90/180 天执行完整 bootstrap，并用 `sourceMessageHash` 对预览候选和已确认事件去重，然后才提交增量游标；因此不存在额度耗尽后的游标缺口。多邮箱延期到 Release C，是否开放 3 个账号需根据首发支持负担另行决策。

### 13.3 定价建议

首发测试：

- 国际：Lifetime US$19.99–29.99；
- 中国大陆：Lifetime ¥98–198；
- 可保留低价年付作为价格测试，但产品主推买断；
- 最终价格需结合 Gmail OAuth 审核成本、QQ/163 IMAP 支持负担、现有 IAP 配置和 20 名以上目标用户访谈决定。

### 13.4 现有购买兼容

- 所有已购买 Lifetime 的用户自动获得新 Pro，不得二次收费；
- 已订阅月/季/年的用户在有效期内获得 Pro；
- 关闭新订阅销售前，应确认 App Store Connect 产品状态和恢复购买兼容；
- 不复用旧商品 ID 表达完全不同且更低价格的权益，避免账务和用户预期混乱；
- 若新增买断商品，旧权益映射必须在本地与 StoreKit 验证层统一；
- 会员页继续提供“恢复购买”。

#### 统一权益真值

现状同时存在 StoreKit、旧后端 `isPro`、兑换码/人工授权和本地缓存，Release A 必须收敛为 `EntitlementSnapshot`：

| 来源 | 迁移规则 | 有效性 |
|---|---|---|
| StoreKit Lifetime | 读取 verified current entitlement | 永久，除非交易被撤销 |
| StoreKit 自动续订 | 读取 verified transaction、expiration、revocation、billing retry/grace period | 按 StoreKit 状态 |
| 旧兑换码 / 人工 Lifetime | 迁移窗口内由旧后端签发不可伪造的 grandfather 凭据，并保存到本机及用户私有 iCloud | 永久，保留来源 |
| 旧后端限期 Pro | 签发包含明确到期时间的 grandfather 凭据 | 到期后失效 |
| UserDefaults `isPro` | 仅作迁移线索，不可单独授予权益 | 不作为真值 |

真值优先级：已验证 StoreKit / 已验证 grandfather 凭据 > 尚在有效期内的离线快照。退款或 revocation 高于旧缓存；Lifetime 凭据可长期离线验证；订阅离线只缓存到其已签名到期时间/宽限期。家庭共享严格按 StoreKit 商品配置，不自行推断。

`EntitlementCredential` 使用 RFC 7515 JWS Compact Serialization：`BASE64URL(protectedHeader).BASE64URL(payload).BASE64URL(signature)`。客户端直接验证收到的两个编码段及 signature，不重新序列化 payload。protected header 固定为 `{"alg":"ES256","kid":"<key-id>","typ":"JOSE"}`；只接受 ES256 和 App 内置公钥集合中的 `kid`。payload schema 固定为：

- `credentialVersion: Int`
- `jti: UUID`
- `iss: String`
- `sub: String`（legacy user ID 的带服务端 pepper hash，不使用邮箱）
- `bundleID: String`
- `entitlementType: lifetime / subscription`
- `productID: String`
- `sourceType: redeem / manualGrant / legacySubscription`
- `sourceID: String`
- `iat: Int64`（UTC NumericDate 秒）
- `exp: Int64?`（lifetime 必须为空，subscription 必填）

同一 `jti` 或 `(sourceType, sourceID)` 只接受一份凭据。App 内置按 `kid` 选择的只读公钥集合；密钥轮换只能新增公钥，不能删除仍可能验证历史 Lifetime 的旧公钥。凭据仅保存在本机 Keychain 与用户私有 `JobPalV2Zone`，不进入 JSON 导出、日志或埋点。跨设备恢复从私有 iCloud 获取；未启用 iCloud 的用户在旧后端关闭前必须通过旧账号重新签发/恢复，产品需明确告知此限制。

签发后需要撤销的旧凭据使用独立 `EntitlementRevocation` JWS，不得修改原 JWS。它使用相同 protected header/Compact Serialization，payload 为 `revocationVersion`、`credentialJTI`、`revokedAt: Int64 NumericDate`、`reasonCode`、`iat`。旧后端关闭前需完成最终 revocation 集同步；迁移为正式 grandfather 的 Lifetime 在关闭后按既有承诺离线有效。

`EntitlementSnapshot` schema：`snapshotVersion`、`evaluatedAt`、`resolvedTier`、`validUntil`、`credentialJTIs`、`storeKitOriginalTransactionIDs`、`gracePeriodUntil`、`lastOnlineVerificationAt`。Snapshot 只缓存计算结果，不单独授予权益；每次 StoreKit 状态或凭据集合变化都重新计算。

移除强制登录和旧后端前，必须完成权益来源盘点、签发迁移凭据、用户抽样核对和恢复购买回归。无法确认来源的用户进入人工复核，不得直接降级。

---

## 14. 隐私、安全与合规要求

### 14.1 数据最小化

- 默认只扫描用户选择时间范围内的邮件；
- 附件默认不下载；
- 完整邮件正文只在内存中处理，不落盘；若系统组件或库无法避免临时文件，则必须写入 `.completeFileProtection` 目录并在本次同步结束、异常恢复启动和 24 小时兜底清理三个时机删除；
- 长期只保存结构化事件和一行用户可见摘要；
- OAuth token 和 QQ/163 客户端授权码只存 Keychain；
- 日志、埋点和崩溃报告中不得包含 token、授权码、邮箱正文、附件、完整邮箱地址或职位私密备注。

发布前维护一份隐私数据清单，逐项列出 analytics、crash reporting、网络库和 SDK 的提供方、端点、字段、保留期、关闭方式与责任人。任何新 SDK 必须先通过该清单审查；无法证明不采集求职内容的 SDK 不得进入 Release A/B。

### 14.2 用户控制

- 连接前解释权限；
- 同步状态始终可见；
- 用户可暂停、断开、清除候选、删除导入数据；
- 对状态变化保持用户确认权；
- 用户拒绝 OAuth、未开启 IMAP 或不愿输入授权码后，产品不降级为不可用状态。

### 14.3 App Store 与第三方要求

- 更新 App Privacy Label，准确申报邮箱相关 User Content；
- 更新隐私政策、条款、支持页和应用内权限说明；
- 完成 Google OAuth 品牌与 scope 验证；
- 完成 Microsoft Entra 应用注册与隐私 URL 配置；
- 核对 QQ/163 当前用户协议、第三方客户端接入规则、IMAP/TLS 参数和客户端授权码说明；
- 国际发布前评估 GDPR/CCPA 数据权利要求；
- 若宣传“原始邮件正文仅本机处理”，隐私文案必须与 OAuth API、IMAP 网络请求、临时文件和日志行为一致，并同时说明确认后的结构化记录可能进入用户私有 iCloud。

---

## 15. 可访问性与质量要求

- 支持 Dynamic Type，新增卡片在最大辅助字号下不截断关键操作；
- VoiceOver 能读出公司、岗位、状态、时间和按钮用途；
- 状态不可只用颜色区分，必须有文字或图标；
- 保留现有深色模式，新增界面不得硬编码只适用于浅色的颜色；
- 触控目标不小于 44×44 pt；
- Reduce Motion 开启时关闭非必要转场；
- 邮箱错误、导入确认、删除确认可使用键盘和 Switch Control 完成；
- 新增页面支持 iPhone SE 尺寸及主流 Pro Max 尺寸。

---

## 16. 埋点与诊断

只记录不含求职内容的产品事件：

- `onboarding_completed`
- `application_created`（source_type，不含公司/岗位）
- `share_import_started/completed/failed`
- `mail_connection_started/completed/revoked`
- `mail_sync_completed`（provider、duration bucket、candidate count）
- `candidate_accepted/edited/ignored/not_job_mail`
- `next_action_created/completed`
- `paywall_viewed/purchase_completed/restore_completed`

禁止埋点：邮件主题、正文、发件人、公司、岗位、URL、简历内容、备注、联系人、薪资原值。

诊断日志需可由用户主动导出，默认进行隐私脱敏。

---

## 17. 数据迁移与回滚

### 17.1 升级迁移

1. 启动时先创建本地备份快照；
2. 读取现有 Job、Interview、Resume、Archive、设置和购买状态；
3. 保留原 ID，将旧状态映射到新基础状态；
4. 为旧记录按现有时间字段生成最小迁移事件；
5. 不为缺少数据的旧记录伪造来源、简历版本或精确申请时间；
6. 迁移成功后写入 migration version；
7. 迁移失败则继续使用旧数据模型打开只读恢复页，并允许导出。

#### 17.1.1 仅旧后端数据迁移契约

Phase 0 先按用户 ID 对比“后端实体数、本机实体 ID、legacy CloudKit 实体 ID”。若生产审计证明不存在仅后端数据，保存带日期和查询版本的审计证据即可关闭本迁移路径；若存在任意记录，则 Release A 必须实现：

1. 旧用户在迁移页使用原账号完成一次授权；新用户和无旧账号用户不看到该流程；
2. 后端返回签名 `LegacyExportBundle`：`exportVersion`、`legacyUserIDHash`、`issuedAt`、jobs/interviews/resumes、每条 `serverRecordID`、附件 hash/下载 URL、entitlement credentials、bundle hash 和 signature；
3. 可解析 UUID 的旧实体保留其 UUID；不可解析的 ID 使用固定 UUIDv5 namespace + `entityType + serverRecordID` 生成稳定 ID；
4. 去重先按稳定 ID，再按 normalized `(company, position, applicationDate day, canonical sourceURL)`；只有完全一致才自动去重；
5. 同 ID/去重键但字段不同的记录进入 `MigrationConflict`，本机、legacy CloudKit、后端三份都保留，由用户选择字段或保留两份，不自动覆盖；
6. Interview/Resume 通过稳定 parent ID 合并；附件下载后校验 hash，再进入原子迁移备份；
7. 完成后生成本地和后端都可验证的 migration receipt：bundle hash、导入/去重/冲突/失败数量和时间；
8. 旧后端至少保留一个公开迁移窗口，且只有在活跃用户盘点、失败队列和人工复核均清零后才能关闭。

### 17.2 下线模块处理

- Explore、AI、公考、Career Profile、MBTI 和 Database Sync 先通过 feature flag 隐藏；
- 保留一个版本周期的可回滚代码，不在首个轻量化版本中直接删除数据库表和旧模型；
- 旧模块产生的用户内容若可导出，必须在下线说明中给出期限和方式；
- 后端服务关闭需另立运维清单，确认无活跃依赖、无待迁移用户、无 App 旧版本硬依赖后执行。

### 17.3 回滚原则

- 回滚构建必须继续理解 v2 zone、事件、下一步、revision 和 tombstone，不得回滚到 1.4.6 数据内核；
- 1.4.6 只作为 legacy 数据输入 fixture，不作为可安全降级目标；
- 若 Release A UI/功能需回滚，发布一个隐藏新入口但保留 v2 数据层的 hotfix；
- v2 每次 schema migration 都保留向前恢复路径和导出能力；
- 在发布前用真实 1.4.6 备份执行“升级 → v2 hotfix 回滚 → 再升级”，验证数据不丢失。

---

## 18. 测试矩阵

### 18.1 核心功能

- 新安装、已有 onboarding 状态、已有登录状态；
- 0 / 1 / 20 / 1000 个职位记录；
- Release A：手动创建、URL 分享、文本分享；Release B：中文截图、英文截图、PDF；
- 相同 URL 重复导入；
- 同公司同岗位重复投递；
- 同公司多个不同岗位并行；
- 职位页面已失效；
- 编辑、归档、恢复、删除和撤销。

### 18.2 邮箱

- Gmail、Outlook.com、Microsoft 365、QQ 邮箱、163 邮箱真实账号；
- Release B：单邮箱退出账号、撤销权限、OAuth token/IMAP 授权码过期；Release C 增加多邮箱测试；
- 首次扫描 30/90/180 天；
- 重复同步、断网中断、增量游标失效；
- Gmail history 404 后重建、Graph deltaLink 失效、分页中途失败；
- 429 `Retry-After`、5xx、网络超时、token rotation、refresh token 被撤销；
- Microsoft 企业租户拒绝授权；
- Outlook 邮件移动文件夹后 immutable ID 去重；
- 两个测试账号出现相同 provider message ID；
- QQ/163 未开启 IMAP、授权码错误/撤销、用户未确认使用单独授权码、账号风控和频率限制；验证所有失败路径均不记录 credential；
- QQ/163 TLS 证书错误、连接超时、服务器中途断开，且不得允许跳过证书验证；
- IMAP Inbox/Spam 文件夹缺失或名称本地化；
- IMAP `UIDVALIDITY` 改变、`HIGHESTMODSEQ` 回退、邮件移动文件夹；
- IMAP 邮件存在/缺失/重复 RFC 5322 `Message-ID` 的去重；
- 使用协议日志验证没有 `STORE`、`EXPUNGE`、SMTP 或修改 flags；
- ATS 确认、笔试、面试、改期、Offer、拒信、职位关闭；
- 转发邮件、长线程、日历邀请、多语言邮件；
- 同公司多个职位的拒信；
- 邮件不含岗位名称或公司使用母公司/品牌别名；
- 普通营销邮件误判；
- 不下载附件验证；
- 断开后 token、游标和候选数据清理验证。

质量标注集不得只使用便利样本：Release B Go/No-Go 至少使用 2,000 封脱敏邮件，Gmail、Outlook、QQ、163 各不少于 300 封，英文/中文各不少于 700 封；Applied、Assessment、Interview、Offer、Rejected 各不少于 120 封，其余类别不足时单独披露，不得并入高频类别掩盖。职位匹配另使用至少 2,500 个“邮件—候选职位”标注对，其中同公司多职位不少于 500 对。训练/调规则集与最终验收集按邮件线程隔离，至少 30% 为从未用于调规则的独立测试集。分别报告 Macro Precision、Macro Recall、高置信度匹配 Precision、未匹配率和错误职位分布，并固定高置信度阈值版本。Offer、拒信、撤回在 beta 真实数据中出现错误职位建议即触发人工复盘和规则修复，不允许只看总体平均值。

### 18.3 日历与通知

- 系统通知允许/拒绝/后续关闭；
- 设备时区切换、夏令时、跨国面试；
- 全天事件、无明确时区、改期和取消；
- 修改/完成/删除后旧通知不再触发；
- App 重装和 iCloud 恢复后的通知重建。

### 18.4 数据与购买

- 1.4.6 真实数据升级；
- UserDefaults 与 CloudKit 冲突合并；
- JSON 旧格式导入和新格式导出；
- 旧 Lifetime、月付、季付、年付恢复购买；
- 家庭共享与不同 Apple ID 边界按 StoreKit 配置验证；
- 免费 20 条限制与已超过限制的旧用户；
- 购买中断、退款、过期和离线 entitlement 缓存。

### 18.5 视觉与国际化

- 逐页与现有 App Store 截图、保留页面的发布前截图对比；
- 使用 §5.1 固定的 snapshot 环境、基线构建和差异 mask；
- 浅色/深色、英文/简体中文；
- iPhone SE / 标准 / Pro Max；
- Dynamic Type、VoiceOver、Reduce Motion；
- 长公司名、长岗位名、德语式长文案预留；
- 货币、日期、周起始日和 12/24 小时制。

---

## 19. 验收标准

### 19.1 产品验收

- [ ] 新用户无需 JobPal 账号即可进入首页并创建职位；
- [ ] 旧用户升级后职位、面试、简历、归档、设置和购买状态无丢失；
- [ ] Explore、AI、公考、Career Profile、MBTI 入口不再出现在主流程；
- [ ] 首页、日历、分析、我的、手动新增、职位详情的保留区域与原视觉一致；
- [ ] Release A 用户可通过 URL 和文本分享创建职位；图片 OCR/PDF 若纳入 Release B 构建则按 FR-04 验收，否则明确延期且不阻塞邮箱发布；
- [ ] Gmail、Outlook、QQ、163 都只能在 JobPal 内明确连接后同步；已绑定 Apple Mail 不视为已授权；
- [ ] 产品没有读取 Apple Mail 本地数据库或系统邮箱凭据的代码路径与误导文案；
- [ ] 所有邮件识别结果在改变职位状态前经过用户确认；
- [ ] 同一公司多个职位不会仅按公司名错误关联；
- [ ] 面试/测评/截止日期可生成真实本地提醒；
- [ ] 断网时基础记录能力正常；
- [ ] 用户能断开邮箱、清除候选、导出和删除数据；
- [ ] 已购 Lifetime 用户自动拥有新 Pro。

### 19.2 视觉验收

- [ ] 未变化的功能区域无布局、颜色、字体、圆角和交互重做；
- [ ] 新增界面只使用现有设计 token 和组件；
- [ ] 旧五状态颜色保持不变；
- [ ] 主 Tab 删除两项后仍沿用原 TabView 样式；
- [ ] 保留 Home=`0`、Analytics=`3`、Profile=`4` 的 tag，并正确迁移旧 selected-tab 值；
- [ ] 保留页面进行截图回归，非需求范围像素级差异必须解释；
- [ ] 浅色、深色、英文、中文和辅助字号全部通过。

### 19.3 技术验收

- [ ] OAuth token 与 QQ/163 客户端授权码仅保存在 Keychain；
- [ ] 无邮件正文、token、授权码或用户求职内容进入日志和埋点；
- [ ] 完整邮件正文解析后不持久化；
- [ ] 邮件增量同步可恢复、可去重；
- [ ] 数据迁移可重复执行且幂等；
- [ ] 原子备份覆盖 UserDefaults、文件、manifest 和记录清单；解码/迁移失败不会把用户数组置空；
- [ ] v2 zone 与 legacy zone 隔离，本地/iCloud 合并不会无条件覆盖较新数据；
- [ ] 旧客户端继续写 legacy zone 时只生成可审阅变更，不静默覆盖 v2；
- [ ] StoreKit、兑换码、后端授权和缓存按统一 entitlement snapshot 迁移；
- [ ] Share Extension 使用 App Group 原子队列，不直接写主 App UserDefaults；
- [ ] Gmail history 404 与 Outlook deltaLink 失效可恢复且不重复候选；
- [ ] Outlook 使用 Immutable ID，复合去重键包含 provider/account/message；
- [ ] QQ/163 `UIDVALIDITY` 改变后可重建索引，RFC Message-ID/UID 回退去重不会重复创建候选；
- [ ] QQ/163 连接全程 TLS，协议日志证明只读且不会改变邮件已读状态或 flags；
- [ ] 删除与断开操作符合界面说明；
- [ ] Gmail 正式发布前完成所需 OAuth 验证；
- [ ] QQ/163 的服务商参数、授权步骤和真实账号回归在上架构建中通过；
- [ ] App Privacy Label 与实际行为一致。

---

## 20. 发布计划

### Phase 0：兼容与发布门（不承诺固定 1 周）

- 固化现有 App Store 页面截图和主要页面快照；
- 建立 1.4.6 真实数据 fixture，覆盖本机、图片/简历文件、legacy CloudKit、仅后端数据和四类旧权益来源；
- 为 Explore、AI、公考、Career Profile、MBTI、Database Sync 建立 feature flag；
- 发布一个兼容提示版本，提示 iCloud 用户升级所有设备；
- 完成 `JobPalV2Zone`、原子备份、冲突确认、tombstone 和 entitlement snapshot 的技术验证；
- 盘点仅后端存在的数据和兑换码/人工权益，跑通签名 grandfather 凭据；
- 完成国际品牌名初筛和专业商标检索；
- 建立 Gmail/Microsoft 开发者项目和 OAuth 测试配置；建立 QQ/163 测试账号、IMAP 授权码、ProviderConfig 和授权引导基线。

Phase 0 Go/No-Go：迁移 fixture 全部可重复执行；不会清空数组或 local-wins 覆盖；旧购买样本 100% 映射；否则不得进入 Release A。

### Release A（2.0）：本地轻量 Tracker

- 移除强制登录和非核心入口；
- 替换 onboarding；
- 实现新状态、事件、下一步和本地通知；
- 实现 Share Extension 的 App Group 队列与 URL/文本导入；图片 OCR/PDF 不阻塞本次发布；
- 简历版本关联；
- 完成 CloudKit v2、旧数据和全部旧购买来源迁移；
- TestFlight 邀请 10–20 名高频投递用户。

Release A Go/No-Go：§19 中不涉及邮箱的验收项全部通过；10 名用户中至少 7 名可独立完成分享记录；迁移和视觉回归无阻塞问题。Release A 可以单独上架，不承诺邮箱上线日期。

### Release B（2.1）：四服务商单邮箱直连自动整理

- Gmail/Outlook OAuth API 直连；
- QQ/163 授权码 + IMAPS 只读直连；
- 单账号、前台增量同步、Gmail/Graph/IMAP 游标恢复、本地规则识别、职位匹配；
- 待确认列表与准确率反馈；
- 可选图片 OCR/PDF 导入；
- 隐私政策、App Privacy、OAuth verification、IMAP 授权说明；
- 建立 provider × 语言 × 事件类型分层标注集和外部 API 回归套件。

四家服务商使用独立 feature flag 分批开放，某一家未通过发布门不阻塞其他已通过服务商，但会员页只能展示已经正式交付的服务商。

Release B Go/No-Go：Gmail production 验证完成；Microsoft 受管账号失败路径通过；QQ/163 TLS、只读协议、授权码撤销和真实账号回归通过；2,000 封分类集与 2,500 个匹配对达到 §18.2 阈值；真实 beta 中 Offer/拒信/撤回没有错误职位建议；隐私数据清单和删除/断开流程通过。未满足的 provider 保持 TestFlight/feature flag，不开放收费。

### Release C（2.2+）：商业化扩展与国际发布

- 完成新品牌决策；
- 更新 App Store 名称、副标题、截图和描述；
- 配置新 Pro/Lifetime 商品及旧权益映射；
- 英文优先上架文案与中文本地化；
- 根据支持负担决定是否增加最多 3 个邮箱、自定义流程、Archive/自定义 Outlook 文件夹、职位描述快照和高级统计；
- 小规模发布，观察 4 周留存、付费和支持负担后再决定投放。

---

## 21. 关键风险与应对

| 风险 | 影响 | 应对 |
|---|---|---|
| Gmail OAuth 验证周期或要求超预期 | 延迟核心差异化功能 | Release A 可独立发布；Gmail 不提前作为已交付付费承诺 |
| QQ/163 IMAP 参数、风控或授权流程变化 | 国内邮箱连接失败、客服成本上升 | 只做两家预设、版本化 ProviderConfig、真实账号回归、按 provider 独立 feature flag |
| 用户不信任客户端授权码 | QQ/163 连接率低 | 只接受单独授权码、不接收主密码、Keychain 存储、透明说明撤销方式 |
| 邮件误判或错配职位 | 严重损害信任 | 本地规则、置信度、用户确认、可撤销；拒信/Offer 禁止静默更新 |
| 用户不愿授权邮箱 | 自动化采用率不足 | 分享导入与手动记录必须独立好用；连接前透明说明 |
| 基础 tracker 免费竞品强 | 付费转化低 | 只为省维护和高级组织收费，不卖基础看板 |
| 品牌重名 | 国际上架/营销风险 | 发布前名称与商标检索，准备 rebrand |
| 状态扩展破坏旧统计 | 存量用户数据不可信 | 基础状态归并、迁移回归、前后口径对照 |
| 下线旧模块导致反弹 | 老用户流失 | feature flag、下线说明、旧购买 grandfather、保留数据导出 |
| iCloud 冲突覆盖 | 数据丢失 | 稳定 ID、时间戳、删除标记和冲突测试，禁止本地无条件覆盖 |
| 新旧 App 同时写 CloudKit | v2 字段丢失或状态回退 | v2 独立 zone、兼容提示版本、legacy 只读审阅导入 |
| 旧权益来源不统一 | 付费用户被错误降级 | entitlement snapshot + 签名 grandfather 凭据 + 人工复核 |
| Share Extension 容器隔离 | 丢导入或并发损坏 | App Group 原子队列，Extension 不直写主存储 |

---

## 22. 发布前必须回答的开放问题

### 22.1 强制发布门

Release A 上架前：

- [ ] 完成生产数据盘点，证明“仅旧后端数据”不存在，或完整交付 §17.1.1 迁移；
- [ ] 确认月/季/年订阅对新用户的销售策略，并完成全部旧权益来源迁移抽样；
- [ ] CloudKit v2 fixture、原子备份、并发冲突、event tombstone 和 hotfix 回滚全部通过；
- [ ] 完成 analytics/crash SDK 隐私清单，无法证明安全的 SDK 已移除。

Release B 正式开放及收费前：

- [ ] Gmail restricted-scope production OAuth verification 完成；
- [ ] Microsoft production app registration、个人账号和受管企业账号失败路径通过；
- [ ] QQ/163 当前官方 IMAP 参数、TLS、授权码生成/撤销和真实账号回归通过；
- [ ] 协议测试证明 QQ/163 使用只读命令且不会改变邮件已读状态、flags 或服务器内容；
- [ ] §18.2 分类/匹配质量门通过；
- [ ] 邮箱删除、OAuth provider revoke、IMAP 授权码本机清除/用户撤销指引、游标失效重建和隐私披露通过审核；
- [ ] 国际发布使用的品牌名已完成目标市场专业检索。

任一门未通过，对应功能只能保持 feature flag/TestFlight，不得以已交付权益收费。

### 22.2 待决策问题

1. 国际品牌最终名称是什么，目标市场的商标和 App Store 名称是否可用？
2. Gmail production OAuth verification 的实际周期、材料和潜在审核成本是多少？
3. Pro 邮件首次扫描默认 90 天是否能覆盖目标用户，又不会造成过长等待？
4. 现有月/季/年订阅是否继续向新用户展示，还是只保留恢复与续期？
5. 旧自有数据库中是否存在仅云端、未落地本机的数据，具体数量与一次性迁移窗口是什么？
6. 旧兑换码和人工授权中，哪些是永久、哪些有有效期，后端能否签发可离线验证的迁移凭据？
7. 中国用户的招聘短信是否通过截图/粘贴形成足够高的使用价值？
8. 现有 analytics/crash SDK 是否能证明不收集邮件和求职内容，还是应在 Release A 移除？
9. QQ/163 用户对输入客户端授权码的接受率是否足以支撑长期维护两套 IMAP 预设？

第 4、5、6、8 项必须在 Release A 代码冻结前回答；第 1、2 项阻塞 Release B/C 国际商业发布；第 3、7、9 项可通过 TestFlight 验证。

---

## 23. 用户验证计划

在开发邮箱功能前，招募至少 16 名最近 30 天投递超过 20 个职位的 iOS 用户，其中：

- 至少 4 名主要使用 Gmail；
- 至少 4 名主要使用 Outlook；
- 至少 4 名主要使用 QQ 邮箱；
- 至少 4 名主要使用 163 邮箱；
- 至少 4 名有中英文或跨国求职经历；
- 至少 3 名当前使用 Excel、Notion 或备忘录记录。

验证任务：

1. 不讲解，让用户从一个真实职位页面创建记录；
2. 让用户连接测试邮箱并处理 10 条候选更新；
3. 让用户找到一个两周前投递职位的当前状态和下一步；
4. 询问其是否愿意以 US$19.99 / ¥128 买断；
5. 记录拒绝授权邮箱的原因与可接受替代方式。

继续投入邮箱功能的最低信号：

- 16 人中至少 12 人独立完成分享记录；
- 16 人中至少 10 人认为邮箱整理明显优于现有表格；
- QQ/163 用户中至少 6 人愿意在清楚权限后使用单独客户端授权码；
- 至少 5 人明确愿意按测试价格购买；
- 小规模访谈只验证价值与流程，不替代质量门；邮箱正式开放仍必须通过 §18.2 的 2,000 封分类集、2,500 个匹配对和真实 beta 高风险事件零错配要求。

---

## 24. 参考资料

市场与竞品：

- [Teal Job Application Tracker](https://www.tealhq.com/tools/job-tracker)
- [Simplify Job Application Tracker](https://simplify.jobs/job-application-tracker)
- [Huntr Plan Types and Pricing](https://help.huntr.co/en/articles/10714568-plan-types-and-pricing)
- [Prowl: Job Application Tracker — App Store](https://apps.apple.com/us/app/prowl-job-application-tracker/id6760794893)
- [当前 JobPal 求职记 — App Store](https://apps.apple.com/cn/app/jobpal-%E6%B1%82%E8%81%8C%E8%AE%B0-ai%E6%B1%82%E8%81%8C%E5%8A%A9%E6%89%8B/id6746758577)

平台与 API：

- [Google Gmail API Scopes](https://developers.google.com/workspace/gmail/api/auth/scopes)
- [Google Gmail API Push Notifications](https://developers.google.com/workspace/gmail/api/guides/push)
- [Google OAuth 2.0 for Mobile & Desktop Apps](https://developers.google.com/identity/protocols/oauth2/native-app)
- [Gmail users.history.list](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.history/list)
- [Microsoft Graph Permissions Reference](https://learn.microsoft.com/en-us/graph/permissions-reference)
- [Microsoft Graph Message Delta](https://learn.microsoft.com/en-us/graph/delta-query-messages)
- [Microsoft Outlook Immutable IDs](https://learn.microsoft.com/en-us/graph/outlook-immutable-id)
- [Apple Mail 使用的 IMAP 扩展说明](https://developer.apple.com/documentation/technotes/tn3191-imap-extensions-supported-by-mail)
- [Apple Share Extension](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Share.html)
- [QQ 邮箱第三方客户端授权码帮助](https://help.mail.qq.com/detail/106/985)
- [网易邮箱帮助中心](https://help.mail.163.com/)
- [Apple SMS and MMS Message Filtering](https://developer.apple.com/documentation/identitylookup/sms-and-mms-message-filtering)
- [Apple App Extension Shared Containers](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionScenarios.html)
- [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)

品牌风险参考：

- [同名 JobPal 求职产品](https://www.jobpal.online/)
- [SmartRecruiters Legal 页面中的 jobpal 历史材料](https://www.smartrecruiters.com/legal/)
- [公开 JOBPAL 商标聚合记录](https://furm.com/trademarks/jobpal-97192367)

---

## 25. 一句话开发准则

> 如果一个改动不能让“记录更快、进度更准、下一步更清楚”，就不进入这个版本；如果原有功能仍被保留，就不重新设计它。
