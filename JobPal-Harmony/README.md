# JobPal Harmony

JobPal 鸿蒙客户端（ArkTS + ArkUI），面向 HarmonyOS 手机/平板，覆盖求职管理、AI 助手、职位发现、订阅支付与账号体系。

## 功能概览

### 1. 首页（Dashboard）
- 职位看板：状态筛选、搜索、置顶、归档、收藏
- 职位详情与进度追踪
- 新增/编辑职位，新增面试并联动状态

### 2. 发现（Explore）
- 对接后端职位聚合：关键词/城市/来源/薪资/远程过滤
- 智能排序结果展示（结合用户求职意向）
- 职位详情、原站跳转、收藏管理

### 3. AI 助手
- AI 聊天（SSE）+ 人格化主题
- 8 种人格：太监、皇家侍从、高冷御姐、甜妹、小奶狗、闺蜜姐姐、霸道总裁、专业顾问
- JD 解析、JD 匹配、面试通知解析、简历优化
- 已封装 OCR 服务（`OCRService` 调用后端 `/api/ocr/extract`）
- 当前“添加职位”页面的图片 OCR 流程仍在完善中（现为占位实现）

### 4. 数据与成长
- 求职统计（投递/面试/Offer 等）
- 面试统计页与趋势视图
- MBTI 测试与结果记录

### 5. 我的（Profile）
- 账号体系：华为账号登录 + 手机号登录（验证码/密码）
- 用户资料、求职意向、职业档案
- 简历管理、已归档职位、收藏职位
- AI 使用信息、隐私设置、语言与外观设置
- 数据导入导出（JSON）

### 6. 订阅与支付
- 华为 IAP：月度/季度/年度/终身会员
- 支持恢复购买、未完成订单补发货
- 购买结果同步后端：`/api/payment/huawei/sync-purchase`

### 7. 云同步
- 已提供 `CloudSyncService` 的 `/api/sync/upload`、`/api/sync/download` 调用框架（需登录 + Pro）
- 当前客户端侧主要收集 `jobs/resumes/mbtiResults/savedJobIds/settings`
- 与后端完整同步模型（如面试、聊天会话等）仍需进一步对齐，冲突合并策略与主流程接入仍在完善

## 技术栈

- ArkTS + ArkUI
- NetworkKit（HTTP）
- AccountKit（华为账号）
- IAP Kit（华为应用内购买）
- Preferences（本地持久化）

## 项目结构

```text
JobPal-Harmony/
├── AppScope/                             # 应用级配置
├── entry/src/main/ets/
│   ├── pages/                            # 页面（首页/发现/AI/数据/我的）
│   ├── services/                         # AI/鉴权/数据/IAP/同步/职位服务
│   ├── models/                           # 业务模型
│   ├── constants/                        # 常量配置
│   └── entryability/
├── build-profile.json5
├── oh-package.json5
└── README.md
```

## 开发环境

- DevEco Studio 5.0+
- HarmonyOS SDK 5.0+（工程目标可到 6.0.1）
- Node.js 16+

## 启动步骤

### 1. 安装依赖

在 `JobPal-Harmony` 目录执行依赖安装（DevEco 通常会自动触发）：

```bash
ohpm install
```

### 2. 配置签名

工程已包含 `build-profile.json5` 的签名配置位。若在你本地不可用，请替换为自己的证书、profile 与密码配置。

### 3. 配置后端地址

当前代码中 API 基地址分散在多个服务文件，常见值为 `http://120.55.96.42:8000/api`。

建议统一检查并替换：
- `entry/src/main/ets/services/DataManager.ets`
- `entry/src/main/ets/services/AIService.ets`
- `entry/src/main/ets/services/JobListingService.ets`
- `entry/src/main/ets/services/OCRService.ets`
- `entry/src/main/ets/services/PaymentService.ets`
- `entry/src/main/ets/services/CloudSyncService.ets`
- `entry/src/main/ets/constants/Config.ets`

### 4. 配置华为能力

- 华为账号登录：确保客户端 `client_id` 与后端配置一致
- 华为 IAP：商品 ID 与后端映射保持一致（`com.jobpal.*`）

### 5. 运行

使用 DevEco Studio 连接真机或模拟器后运行 `entry` 模块。

## 鉴权说明

通过 `AuthService` 自动附加请求头：
- 登录后：`Authorization: Bearer <token>`
- 始终携带：`X-User-Id`（匿名设备 ID）
- 版本信息：`X-App-Version`

这与后端“Token 优先、匿名回退”的策略一致。

## 后端依赖

Harmony 端主要依赖以下接口：
- 认证：`/api/auth/*`
- AI：`/api/ai/*`、`/api/ai/chat*`
- OCR：`/api/ocr/extract`
- 职位与收藏：`/api/jobs*`、`/api/saved-jobs/*`
- 职业档案：`/api/career-profile*`
- 同步：`/api/sync/*`
- 支付：`/api/payment/huawei/*`、`/api/payment/user/pro-status`

## 备注

- 云同步服务 `CloudSyncService` 当前属于预留能力，尚未形成完整、稳定的全量云同步体验。
- 若 IAP 环境未就绪（华为账号/地区能力限制），订阅页会降级提示并阻止购买。
