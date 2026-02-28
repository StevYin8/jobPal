# JobPal iOS

JobPal iOS 客户端，基于 SwiftUI，覆盖求职全流程：职位管理、面试管理、职位发现、AI 助手、数据分析、账号与订阅。

## 核心能力

### 1. 首页（求职看板）
- 职位全生命周期管理：`意向 / 已投递 / 面试中 / Offer / 已拒`
- 职位详情、进度轨迹、备注、联系人、归档与恢复
- 面试记录联动管理（新增面试会自动推进职位状态）

### 2. 发现（职位探索）
- 接入后端职位聚合列表（智能排序）
- 支持关键词/城市/来源/薪资/远程筛选
- 职位详情查看、跳转原始链接、收藏与取消收藏

### 3. AI（求职助手）
- AI 聊天：SSE 流式优先，`/ai/chat/sync` 自动回退
- 8 种 AI 人格主题（含人格化 prompt）
- JD 解析、JD 匹配、面试通知解析、简历优化
- 支持“添加职位/添加面试”AI 解析流程
- 支持图片 OCR（Vision）辅助提取 JD 文本

### 4. 数据（Analytics）
- 申请漏斗、面试统计、趋势与行动建议
- 仪表盘总览、近期活动、阶段表现

### 5. 我的（Profile）
- 登录与账号：手机号验证码/密码、Apple 登录
- 求职意向与职业档案（Career Profile）
- 简历管理（上传、预览、默认简历）
- MBTI 测试与历史结果
- 数据导入导出（Pro）
- 订阅升级（StoreKit 2）、恢复购买
- 语言、外观、隐私与账号设置

## 免费版与 Pro

基于当前实现：
- 免费版限制：最多 3 个职位、每职位最多 2 场面试、最多 1 份简历
- Pro 解锁：数量限制放开、更多 AI 能力、数据导入导出、云同步能力
- AI 额度由后端统一控制（`/api/ai/chat/usage` 与 `/api/ai/quota`）

## 技术栈

- Swift 5
- SwiftUI + Combine
- StoreKit 2（订阅）
- CloudKit（iCloud 同步）
- Vision / PDFKit（OCR 与文档能力）

## 项目结构

```text
JobPal-Ios/
├── JobPal/
│   ├── Views/               # 页面
│   ├── Services/            # 网络/鉴权/同步/支付/AI
│   ├── Models/              # 业务模型
│   ├── ViewModels/          # 状态与交互逻辑
│   └── JobPalApp.swift      # 应用入口
├── JobPal.xcodeproj
└── README.md
```

## 运行环境

- macOS + Xcode 16+
- iOS 16.6+
- 有效 Apple Developer 签名能力（调试可用个人团队）

## 启动步骤

### 1. 打开工程

```text
JobPal-Ios/JobPal.xcodeproj
```

### 2. 配置签名与能力

在 Xcode Target 中确认：
- `Sign in with Apple`
- `iCloud (CloudKit)`
- `In-App Purchase`

### 3. 配置后端地址

当前代码中 API 地址分散在多个服务文件，最常见为：
- `http://120.55.96.42:8000/api`
- `https://jobpal.stevyin.com/api`（CareerProfileService）

建议统一替换以下文件中的 `apiBase/baseURL`：
- `JobPal/Services/AuthService.swift`
- `JobPal/Services/AIService.swift`
- `JobPal/Services/AIChatService.swift`
- `JobPal/Services/DataManager.swift`
- `JobPal/Services/DatabaseSyncManager.swift`
- `JobPal/Services/JobListingService.swift`
- `JobPal/Services/SavedJobsService.swift`
- `JobPal/Services/UserProfileManager.swift`
- `JobPal/Services/CareerProfileService.swift`
- `JobPal/Services/StoreKitManager.swift`（购买同步到服务端）

### 4. 运行

选择模拟器或真机，执行 `Cmd + R`。

## 后端依赖

iOS 端依赖 `JobPal-backend` 的以下接口分组：
- 认证：`/api/auth/*`
- AI：`/api/ai/*`、`/api/ai/chat*`
- 职位探索：`/api/jobs*`
- 收藏：`/api/saved-jobs/*`
- 职业档案：`/api/career-profile*`
- 同步：`/api/sync/*`
- 支付：`/api/payment/apple/*`、`/api/payment/user/pro-status`

## 注意事项

- 若未配置 CloudKit 容器或 iCloud 权限，CloudKit 同步相关功能会不可用。
- 若 StoreKit 商品 ID 与后端映射不一致，订阅状态同步会失败。
- 登录后客户端会触发购买状态回传，确保后端 `SECRET_KEY` 与 Token 验证链路一致。
