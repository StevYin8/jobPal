# JobPal v2 开发状态

基线：`dev_codex` (`8651e2c`)  
实现分支：`dev_codex_new`

## 已实现（Release A）

- 离线优先启动，不再强制登录；保留旧账号数据兼容路径。
- Home / Analytics / Profile 三个主 Tab，保留 tag `0 / 3 / 4`，旧 `1 / 2` 与未知值迁移到 Home。
- Explore、AI、公考、Career Profile、MBTI、Database Sync 使用 feature flag 隐藏。
- `Job` 原 ID 原位演进：双流程模板、详细阶段、来源、简历版本、事件、下一步和同步元数据。
- 旧五态兼容迁移、迁移前本地快照、append-only 事件 reducer、supersede / reversal 投影规则。
- 下一步编辑、过期展示、本地通知（1 小时 / 1 天）和时区重新校验。
- 职位详情时间线、来源、下一步；日历合并下一步任务；JSON 导入导出保持免费。
- Share Extension URL / 文本导入，使用 App Group 队列，主 App 内确认后创建记录。
- CloudKit legacy record 增加 v2 payload 兼容字段，避免旧同步路径丢失新增字段。
- 中英文 onboarding / 会员核心文案调整；新增 reducer、迁移和 Tab 回退测试。

## 已实现（Release B，代码路径）

- Gmail / Microsoft OAuth 授权码 + PKCE，OIDC 签名、issuer、audience、时效和 nonce 校验；凭据仅存 Keychain。
- Gmail History API 与 Microsoft Graph Delta 增量同步；游标失效时自动按回看窗口重建，Microsoft 使用 ImmutableId。
- QQ / 163 使用独立客户端授权码、TLS IMAPS、`EXAMINE` / `BODY.PEEK` 只读命令白名单与 UIDVALIDITY 游标。
- 原始邮件正文只在内存中进入本地规则引擎；持久化内容仅包含脱敏展示、结构化建议、哈希和同步游标。
- 中英文投递、测评、招聘沟通、面试、改期、Offer、拒绝和关闭规则；优先按外部 Job ID、链接、公司与职位匹配。
- 所有邮件更新先进入待确认箱。Offer、拒绝、关闭不能批量接受，确认后才写入 append-only 事件。
- 免费版支持 1 个邮箱、最近 30 天和最多 10 条一次性预览；Pro 支持持续增量同步。
- Share Extension 支持 URL、文本、图片和 PDF；图片使用 Vision OCR，PDF 只读取第一页，附件单项上限 20 MB、队列上限 50、7 天清理。

## 已实现（Release C，代码路径）

- Pro 最多连接 3 个邮箱，可包含同一服务商的多个账号。
- Outlook Pro 用户可选择额外同步 Archive 文件夹；Inbox 与 Junk Email 保持默认范围。
- Pro 自定义工作流支持命名、阶段增删/排序、统计状态映射，并在职位上保存稳定 workflow/stage ID。
- 职位描述保存为带采集时间的快照，可在职位详情中独立查看和删除。
- Pro 高级分析按投递来源和简历版本显示面试转化率；样本少于 5 的分组不展示。
- Provider 开关、OAuth Client ID 与 Redirect URI 已集中到 Info 配置。所有邮箱服务商默认关闭，完成对应发布门后逐一打开。

## 验证结果

- iOS Simulator Debug build（主 App + Share Extension）通过。
- `ApplicationTrackingTests` 9/9 通过，包括中英文邮件分类、OAuth/IMAP 去重 ID 和自定义工作流编解码。
- 全量单测 80/80 通过。修复了后端权威记忆无法生成运行期镜像、简历段落标题误命中正文单词、异步卡片测试固定等待不稳定，以及快捷入口文案契约漂移。
- 修复了无签名测试宿主初始化指定 CloudKit container 时的启动崩溃，单测现在可正常进入 XCTest。

## 正式发布门（仍需外部配置或验收）

- Google OAuth consent screen / Gmail restricted-scope production verification、正式 Client ID 与 redirect URI。
- Microsoft Entra 正式应用注册，以及个人账号和受管组织账号的成功/策略阻止路径回归。
- QQ / 163 各 1 个真实测试账号完成 TLS、只读行为、错误授权码和撤销后的回归。
- PRD 指定的 2,000 封脱敏邮件分类集、2,500 个邮件—职位匹配对和 beta 高风险事件零误改验收。
- Apple Developer 中的 App Group、Share Extension bundle ID、CloudKit production schema，以及真机分享、通知与签名验证。
- Release C 品牌终选、商标/域名检索、App Store 中英文元数据、截图、隐私清单和正式商品 ID 映射。

对应门槛通过前，`JOBPAL_ENABLE_GMAIL`、`JOBPAL_ENABLE_MICROSOFT`、`JOBPAL_ENABLE_QQ`、`JOBPAL_ENABLE_163` 必须保持 `false`。这意味着代码可进入内部构建，但不能把邮箱能力宣称为已对公众发布。

OAuth 正式构建还必须在受保护的构建配置中提供 `JOBPAL_GOOGLE_CLIENT_ID`、`JOBPAL_GOOGLE_REDIRECT_URI`、`JOBPAL_GOOGLE_CALLBACK_SCHEME`、`JOBPAL_MICROSOFT_CLIENT_ID`、`JOBPAL_MICROSOFT_REDIRECT_URI` 和 `JOBPAL_MICROSOFT_CALLBACK_SCHEME`。仓库不保存正式凭据；未解析的构建变量会被代码视为缺少配置。
