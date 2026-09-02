# JobPal v2 开发状态

基线：`dev_codex` (`8651e2c`)  
实现分支：`dev_codex_new`

## 本次已实现（Release A）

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

## 尚未宣称完成

- Release B 邮箱直连与邮件候选确认：Gmail production verification、Microsoft 受管账号失败路径、QQ/163 TLS 只读与真实账号回归尚未满足。
- PRD 要求的 2,000 封脱敏邮件分类集、2,500 个邮件—职位匹配对及 beta 高风险事件验收尚无外部数据。
- App Group、Share Extension bundle ID 和新增 CloudKit 字段仍需在 Apple Developer / CloudKit Dashboard 配置并部署 schema。
- iOS Simulator Debug build 已通过；`ApplicationTrackingTests` 5/5 通过。真机分享、通知与签名仍需在已配置 Apple Developer App Group 的设备环境执行。

Release B provider 在上述门槛通过前应持续保持 feature flag 关闭，不进入收费权益文案。
