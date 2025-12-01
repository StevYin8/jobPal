# JobPal 求职记 - 后端开发需求文档

## 一、项目概述

### 1.1 产品简介
**JobPal (求职记)** 是一款面向中文用户的求职管理工具 iOS 应用，旨在帮助用户高效管理和追踪求职流程。目标用户包括应届毕业生、海外留学生及有跳槽计划的职场人士。

### 1.2 技术栈
- **前端**: iOS 原生应用，使用 SwiftUI + Swift 5.3+ 开发
- **最低支持版本**: iOS 14.0
- **架构模式**: MVVM
- **当前数据存储**: 本地存储 (UserDefaults + JSON编码)

### 1.3 后端开发目标
为 JobPal iOS 应用开发配套的后端服务，实现：
- 用户账户体系
- 云端数据同步
- 跨设备数据访问
- 数据备份与恢复
- (可选) 未来扩展功能支持

---

## 二、核心功能模块

### 2.1 用户账户系统

#### 2.1.1 注册/登录
| 功能 | 描述 |
|------|------|
| Apple ID 登录 | 使用 Sign in with Apple 进行第三方登录 |
| 邮箱注册 | 邮箱 + 密码注册方式 |
| 手机号登录 | (可选) 短信验证码登录 |
| 忘记密码 | 邮箱验证重置密码 |

#### 2.1.2 用户信息
```json
{
  "id": "UUID",
  "email": "string (optional)",
  "appleUserId": "string (optional)",
  "phoneNumber": "string (optional)",
  "displayName": "string",
  "avatarUrl": "string (optional)",
  "preferredLanguage": "en | zh-Hans",
  "createdAt": "ISO8601 DateTime",
  "updatedAt": "ISO8601 DateTime"
}
```

### 2.2 订阅/付费系统

#### 2.2.1 订阅产品类型
| Product ID | 类型 | 描述 |
|------------|------|------|
| `com.jobpal.lifetime.pro` | Non-Consumable | 终身Pro版 |
| `com.jobpal.monthly.pro` | Auto-Renewable | 月度订阅 |
| `com.jobpal.quarterly.pro` | Auto-Renewable | 季度订阅 |

#### 2.2.2 免费版限制
- **职位数量**: 最多 3 个
- **面试记录**: 每个职位最多 2 条
- **简历数量**: 最多 1 份
- **数据导入导出**: 不可用

#### 2.2.3 Pro版特权
- 无限职位记录
- 无限面试记录
- 无限简历上传
- 数据导入导出功能
- 云端同步功能

#### 2.2.4 需要验证
后端需要验证 App Store 收据，确认用户的订阅状态。

---

## 三、数据模型定义

### 3.1 职位 (Job)

```json
{
  "id": "UUID",
  "userId": "UUID (关联用户)",
  "companyName": "string (必填)",
  "position": "string (必填)",
  "status": "wishlist | applied | interviewing | offer | rejected",
  "applicationDate": "ISO8601 DateTime (可选)",
  "salary": "string",
  "location": "string (可选)",
  "description": "string (可选)",
  "notes": "string (可选)",
  "contactPerson": "string (可选)",
  "contactEmail": "string (可选)",
  "contactPhone": "string (可选)",
  "isFavorite": "boolean (默认 false)",
  "isPinned": "boolean (默认 false)",
  "selectedResumeId": "UUID (可选，关联简历)",
  "isArchived": "boolean (默认 false)",
  "jobUrl": "string (可选)",
  "descriptionType": "text | images",
  "descriptionImagePaths": ["string"] (可选，图片路径数组),
  "statusUpdatedAt": "ISO8601 DateTime (可选)",
  "createdAt": "ISO8601 DateTime",
  "updatedAt": "ISO8601 DateTime"
}
```

#### 职位状态枚举 (JobStatus)
| 状态值 | 中文名称 | 英文名称 | 颜色 |
|--------|----------|----------|------|
| `wishlist` | 愿望清单 | Wishlist | #FF9500 (橙色) |
| `applied` | 已投递 | Applied | #5856D6 (紫色) |
| `interviewing` | 面试中 | Interviewing | #007AFF (蓝色) |
| `offer` | 已录用 | Offer | #34C759 (绿色) |
| `rejected` | 已中止 | Rejected | #FF3B30 (红色) |

### 3.2 面试 (Interview)

```json
{
  "id": "UUID",
  "jobId": "UUID (关联职位，必填)",
  "userId": "UUID (关联用户)",
  "type": "phone | video | onsite | ability | culture",
  "jobTitle": "string",
  "companyName": "string",
  "customTypeName": "string (自定义面试类型名称)",
  "date": "ISO8601 DateTime",
  "startTime": "string (HH:mm格式)",
  "endTime": "string (HH:mm格式)",
  "location": "string",
  "notes": "string",
  "status": "scheduled | completed | canceled | rescheduled",
  "result": "none | pending | success | failure",
  "feedback": "string (可选，面试反馈)",
  "isAddedToCalendar": "boolean (默认 false)",
  "createdAt": "ISO8601 DateTime",
  "updatedAt": "ISO8601 DateTime"
}
```

#### 面试类型枚举 (InterviewType)
| 类型值 | 中文名称 | 英文名称 |
|--------|----------|----------|
| `phone` | 电话面试 | Phone |
| `video` | 视频面试 | Video |
| `onsite` | 现场面试 | On-site |
| `ability` | 能力测试 | Ability Test |
| `culture` | 文化面试 | Culture Fit |

#### 面试状态枚举 (InterviewStatus)
| 状态值 | 中文名称 | 英文名称 |
|--------|----------|----------|
| `scheduled` | 已安排 | Scheduled |
| `completed` | 已完成 | Completed |
| `canceled` | 已取消 | Canceled |
| `rescheduled` | 已改期 | Rescheduled |

#### 面试结果枚举 (InterviewResult)
| 结果值 | 中文名称 | 英文名称 |
|--------|----------|----------|
| `none` | 无结果 | None |
| `pending` | 等待结果 | Pending |
| `success` | 通过 | Passed |
| `failure` | 未通过 | Failed |

### 3.3 简历 (Resume)

```json
{
  "id": "UUID",
  "userId": "UUID (关联用户)",
  "name": "string (简历名称)",
  "lastUpdated": "ISO8601 DateTime",
  "fileType": "string (如 pdf, docx)",
  "fileSize": "string (如 2.5MB)",
  "fileUrl": "string (文件存储URL)",
  "isDefault": "boolean (是否为默认简历)",
  "createdAt": "ISO8601 DateTime",
  "updatedAt": "ISO8601 DateTime"
}
```

---

## 四、API 接口设计

### 4.1 认证接口

#### POST /api/v1/auth/apple
Apple ID 登录
```json
// Request
{
  "identityToken": "string",
  "authorizationCode": "string",
  "fullName": "string (可选)",
  "email": "string (可选)"
}

// Response
{
  "accessToken": "string",
  "refreshToken": "string",
  "user": { ... },
  "isNewUser": "boolean"
}
```

#### POST /api/v1/auth/register
邮箱注册
```json
// Request
{
  "email": "string",
  "password": "string",
  "displayName": "string"
}
```

#### POST /api/v1/auth/login
邮箱登录
```json
// Request
{
  "email": "string",
  "password": "string"
}
```

#### POST /api/v1/auth/refresh
刷新Token
```json
// Request
{
  "refreshToken": "string"
}
```

#### POST /api/v1/auth/logout
登出

### 4.2 用户接口

#### GET /api/v1/users/me
获取当前用户信息

#### PUT /api/v1/users/me
更新用户信息
```json
// Request
{
  "displayName": "string",
  "preferredLanguage": "string"
}
```

#### DELETE /api/v1/users/me
删除用户账户

### 4.3 职位接口

#### GET /api/v1/jobs
获取职位列表
- Query参数: `status`, `isArchived`, `isFavorite`, `isPinned`, `page`, `limit`, `sortBy`, `order`

#### POST /api/v1/jobs
创建职位
```json
// Request Body: Job对象 (不含id, userId, createdAt, updatedAt)
```

#### GET /api/v1/jobs/:id
获取职位详情

#### PUT /api/v1/jobs/:id
更新职位

#### DELETE /api/v1/jobs/:id
删除职位（同时删除关联的面试记录）

#### PUT /api/v1/jobs/:id/archive
归档职位

#### PUT /api/v1/jobs/:id/unarchive
取消归档

#### PUT /api/v1/jobs/:id/favorite
切换收藏状态

#### PUT /api/v1/jobs/:id/pin
切换置顶状态

### 4.4 面试接口

#### GET /api/v1/interviews
获取面试列表
- Query参数: `jobId`, `status`, `result`, `dateFrom`, `dateTo`, `page`, `limit`

#### POST /api/v1/interviews
创建面试记录

#### GET /api/v1/interviews/:id
获取面试详情

#### PUT /api/v1/interviews/:id
更新面试记录

#### DELETE /api/v1/interviews/:id
删除面试记录

#### GET /api/v1/jobs/:jobId/interviews
获取指定职位的面试列表

### 4.5 简历接口

#### GET /api/v1/resumes
获取简历列表

#### POST /api/v1/resumes
上传简历
- Content-Type: multipart/form-data
- 文件字段: `file`
- 其他字段: `name`, `isDefault`

#### GET /api/v1/resumes/:id
获取简历详情

#### PUT /api/v1/resumes/:id
更新简历信息

#### DELETE /api/v1/resumes/:id
删除简历

#### GET /api/v1/resumes/:id/download
下载简历文件

#### PUT /api/v1/resumes/:id/default
设为默认简历

### 4.6 统计接口

#### GET /api/v1/stats/overview
获取求职概览统计
```json
// Response
{
  "wishlistCount": 5,
  "appliedCount": 20,
  "interviewingCount": 8,
  "offerCount": 2,
  "rejectedCount": 10,
  "totalInterviews": 15,
  "responseRate": 0.45,
  "interviewRate": 0.40,
  "offerRate": 0.25
}
```

#### GET /api/v1/stats/weekly
获取周统计数据
```json
// Response
{
  "weeklyApplied": [
    { "date": "2025-12-01", "count": 3 },
    ...
  ],
  "weeklyInterviews": [
    { "date": "2025-12-01", "count": 1 },
    ...
  ],
  "lastWeekAppliedCount": 10,
  "lastWeekInterviewCount": 4
}
```

#### GET /api/v1/stats/funnel
获取漏斗统计数据
```json
// Response
{
  "wishlistTotal": 25,
  "appliedTotal": 20,
  "feedbackTotal": 15,
  "interviewTotal": 10,
  "completedInterviewTotal": 8,
  "offerTotal": 2
}
```

#### GET /api/v1/stats/activity-score
获取活跃度评分
```json
// Response
{
  "score": 75,
  "last30DaysAppliedCount": 15,
  "last30DaysRepliedCount": 8,
  "last30DaysCompletedInterviewCount": 5,
  "last30DaysOfferCount": 1,
  "hasConsecutiveApplies": true,
  "isInactiveForWeek": false
}
```

### 4.7 数据同步接口

#### POST /api/v1/sync/push
上传本地数据变更
```json
// Request
{
  "lastSyncAt": "ISO8601 DateTime",
  "jobs": [ /* 新增/修改的职位 */ ],
  "interviews": [ /* 新增/修改的面试 */ ],
  "resumes": [ /* 新增/修改的简历元数据 */ ],
  "deletedJobIds": ["UUID"],
  "deletedInterviewIds": ["UUID"],
  "deletedResumeIds": ["UUID"]
}
```

#### GET /api/v1/sync/pull
拉取服务器数据变更
- Query参数: `lastSyncAt`
```json
// Response
{
  "jobs": [ /* 服务端更新的职位 */ ],
  "interviews": [ /* 服务端更新的面试 */ ],
  "resumes": [ /* 服务端更新的简历 */ ],
  "deletedJobIds": ["UUID"],
  "deletedInterviewIds": ["UUID"],
  "deletedResumeIds": ["UUID"],
  "serverTime": "ISO8601 DateTime"
}
```

### 4.8 订阅验证接口

#### POST /api/v1/subscription/verify
验证App Store收据
```json
// Request
{
  "receiptData": "string (base64编码的收据)",
  "productId": "string"
}

// Response
{
  "isValid": true,
  "productId": "com.jobpal.lifetime.pro",
  "expiresAt": "ISO8601 DateTime (订阅类为到期时间)",
  "isLifetime": true
}
```

#### GET /api/v1/subscription/status
获取当前订阅状态
```json
// Response
{
  "isSubscribed": true,
  "subscriptionType": "lifetime | monthly | quarterly",
  "expiresAt": "ISO8601 DateTime (可选)",
  "autoRenew": true
}
```

### 4.9 数据导入导出接口 (Pro功能)

#### GET /api/v1/export/all
导出所有数据
- Response: JSON文件下载

#### POST /api/v1/import/all
导入数据
- Content-Type: multipart/form-data
- 文件字段: `file` (JSON格式)

---

## 五、业务逻辑规则

### 5.1 状态流转规则
1. 职位创建时默认状态为 `wishlist`
2. 添加面试记录时，如果职位状态为 `wishlist` 或 `applied`，自动转为 `interviewing`
3. 职位状态变更时，需更新 `statusUpdatedAt` 字段

### 5.2 删除规则
1. 删除职位时，需同时删除该职位下所有面试记录
2. 删除简历时，需删除对应的文件存储
3. 删除用户账户时，需删除所有关联数据

### 5.3 限制规则
1. 免费用户职位数量限制: 3
2. 免费用户每职位面试数限制: 2
3. 免费用户简历数量限制: 1
4. 数据导入导出功能仅Pro用户可用

### 5.4 统计计算规则
- **响应率** = 收到回复数 / 已投递数
- **面试率** = 面试数 / 收到回复数
- **录用率** = Offer数 / 面试数
- **活跃度评分**:
  - 新增投递: +10分/个 (最多5个)
  - 收到回复: +10分/个 (最多3个)
  - 完成面试: +20分/次 (最多3次)
  - 成功录用: +30分/个
  - 连续投递: +5分
  - 一周无操作: -10分

---

## 六、技术要求

### 6.1 安全要求
- 所有API需HTTPS
- JWT Token认证，有效期建议15分钟
- Refresh Token有效期建议30天
- 密码需加密存储（bcrypt）
- App Store收据需服务端验证

### 6.2 性能要求
- API响应时间 < 500ms
- 文件上传支持断点续传
- 分页查询默认每页20条

### 6.3 数据格式
- 所有日期时间使用 ISO8601 格式
- 所有ID使用 UUID v4 格式
- 响应使用 JSON 格式

### 6.4 错误处理
```json
{
  "error": {
    "code": "ERROR_CODE",
    "message": "用户友好的错误信息",
    "details": {} // 可选，详细错误信息
  }
}
```

常见错误码:
| 错误码 | HTTP状态 | 描述 |
|--------|----------|------|
| `UNAUTHORIZED` | 401 | 未授权/Token过期 |
| `FORBIDDEN` | 403 | 无权访问资源 |
| `NOT_FOUND` | 404 | 资源不存在 |
| `VALIDATION_ERROR` | 400 | 请求参数验证失败 |
| `LIMIT_EXCEEDED` | 403 | 超出免费版限制 |
| `SUBSCRIPTION_REQUIRED` | 403 | 需要订阅Pro版 |

---

## 七、文件存储

### 7.1 简历文件
- 支持格式: PDF, DOCX, DOC
- 最大文件大小: 10MB
- 存储方案: 建议使用对象存储 (如 AWS S3, 阿里云 OSS)

### 7.2 职位描述图片
- 支持格式: JPEG, PNG, HEIC
- 最大文件大小: 5MB/张
- 存储方案: 与简历相同

---

## 八、推送通知 (可选扩展)

### 8.1 通知类型
| 类型 | 触发条件 |
|------|----------|
| 面试提醒 | 面试前1天/1小时 |
| 状态变更 | 职位状态更新（多设备同步时） |
| 求职建议 | 一周无操作提醒 |

### 8.2 所需信息
```json
{
  "userId": "UUID",
  "deviceToken": "string (APNs Token)",
  "platform": "ios",
  "createdAt": "ISO8601 DateTime"
}
```

---

## 九、国际化支持

### 9.1 支持语言
- 简体中文 (zh-Hans)
- 英文 (en)

### 9.2 实现方式
- API返回的动态内容无需翻译
- 错误消息需支持多语言，通过 Accept-Language Header 判断

---

## 十、部署建议

### 10.1 技术栈建议
- **后端框架**: Node.js (Express/NestJS) 或 Python (FastAPI/Django) 或 Go
- **数据库**: PostgreSQL
- **缓存**: Redis
- **文件存储**: AWS S3 / 阿里云 OSS / 腾讯云 COS
- **推送服务**: APNs (Apple Push Notification service)

### 10.2 云服务建议
- 国内用户: 阿里云 / 腾讯云
- 海外用户: AWS / GCP

---

## 十一、开发优先级

### Phase 1: 核心功能 (MVP)
1. 用户认证系统 (Apple ID登录优先)
2. 职位CRUD接口
3. 面试CRUD接口
4. 基础统计接口

### Phase 2: 完善功能
1. 简历管理接口
2. 数据同步机制
3. 订阅验证
4. 数据导入导出

### Phase 3: 扩展功能
1. 推送通知
2. 高级统计分析
3. 数据备份与恢复

---

## 附录A: iOS端现有功能清单

| 模块 | 功能 | 状态 |
|------|------|------|
| 仪表盘 | 职位列表展示 | ✅ 已完成 |
| 仪表盘 | 职位筛选(按状态) | ✅ 已完成 |
| 仪表盘 | 添加职位 | ✅ 已完成 |
| 仪表盘 | 编辑/删除职位 | ✅ 已完成 |
| 仪表盘 | 职位收藏/置顶 | ✅ 已完成 |
| 仪表盘 | 职位归档 | ✅ 已完成 |
| 日历 | 面试日历视图 | ✅ 已完成 |
| 日历 | 面试日程展示 | ✅ 已完成 |
| 面试 | 添加面试记录 | ✅ 已完成 |
| 面试 | 编辑/删除面试 | ✅ 已完成 |
| 面试 | 面试反馈记录 | ✅ 已完成 |
| 数据分析 | 概览统计 | ✅ 已完成 |
| 数据分析 | 漏斗图 | ✅ 已完成 |
| 数据分析 | 周趋势图 | ✅ 已完成 |
| 数据分析 | 活跃度评分 | ✅ 已完成 |
| 数据分析 | 求职洞察 | ✅ 已完成 |
| 个人中心 | 简历管理 | ✅ 已完成 |
| 个人中心 | 归档职位 | ✅ 已完成 |
| 个人中心 | 数据导入导出 | ✅ 已完成 |
| 个人中心 | 订阅升级 | ✅ 已完成 |
| 个人中心 | 语言设置 | ✅ 已完成 |
| 个人中心 | 外观设置(深色/浅色) | ✅ 已完成 |
| 个人中心 | 通知设置 | ✅ 已完成 |
| 个人中心 | 隐私设置 | ✅ 已完成 |
| 个人中心 | 帮助与反馈 | ✅ 已完成 |
| 个人中心 | 关于我们 | ✅ 已完成 |

---

## 附录B: 数据导出格式示例

```json
{
  "version": "1.0",
  "exportedAt": "2025-12-01T10:00:00Z",
  "data": {
    "jobs": [
      {
        "id": "550e8400-e29b-41d4-a716-446655440000",
        "companyName": "字节跳动",
        "position": "iOS开发工程师",
        "status": "interviewing",
        "applicationDate": "2025-11-15T00:00:00Z",
        "salary": "30-50K",
        "location": "北京",
        "interviews": [
          {
            "id": "550e8400-e29b-41d4-a716-446655440001",
            "type": "phone",
            "date": "2025-11-20T14:00:00Z",
            "status": "completed",
            "result": "success"
          }
        ],
        "createdAt": "2025-11-10T08:00:00Z"
      }
    ],
    "resumes": [
      {
        "id": "550e8400-e29b-41d4-a716-446655440002",
        "name": "我的简历-2025",
        "fileType": "pdf",
        "isDefault": true
      }
    ]
  }
}
```

---

*文档版本: 1.0*  
*最后更新: 2025-12-01*  
*适用于: JobPal iOS v1.0*
