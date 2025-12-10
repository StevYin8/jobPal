# JobPal 鸿蒙版 (HarmonyOS)

JobPal 的原生鸿蒙版本，使用 ArkTS + ArkUI 开发。

## 功能模块

### 1. 首页 (Dashboard)
- 职位列表展示（支持状态筛选、搜索）
- 职位卡片（显示公司名、职位、薪资、地点、状态）
- 滑动操作（置顶、归档、删除）
- 添加/编辑职位

### 2. 日历 (Calendar)
- 月视图日历
- 面试日期标记
- 面试详情展示
- 即将进行的面试列表

### 3. AI 助手 (AI Chat)
- 8 种 AI 人格选择
- 实时聊天对话
- 快捷问题提示
- JD 智能解析
- 简历匹配分析

### 4. 数据分析 (Analytics)
- 求职概览（投递数、面试数、录用数）
- 状态分布图
- 面试统计
- 近期活动记录

### 5. 我的 (Profile)
- 用户信息管理
- 简历管理（上传、预览、设为默认）
- 订阅会员
- 设置（外观、通知、隐私）
- 关于

## 项目结构

```
JobPal-Harmony/
├── AppScope/                    # 应用级配置
│   ├── app.json5
│   └── resources/
├── entry/                       # 主模块
│   ├── src/main/
│   │   ├── ets/
│   │   │   ├── entryability/   # 入口能力
│   │   │   ├── models/         # 数据模型
│   │   │   │   ├── Job.ets
│   │   │   │   ├── Resume.ets
│   │   │   │   └── ChatMessage.ets
│   │   │   ├── services/       # 服务层
│   │   │   │   ├── DataManager.ets
│   │   │   │   ├── AIService.ets
│   │   │   │   └── ThemeManager.ets
│   │   │   └── pages/          # 页面
│   │   │       ├── Index.ets
│   │   │       ├── dashboard/
│   │   │       ├── calendar/
│   │   │       ├── ai/
│   │   │       ├── analytics/
│   │   │       ├── profile/
│   │   │       └── onboarding/
│   │   ├── resources/          # 资源文件
│   │   └── module.json5
│   └── oh-package.json5
├── build-profile.json5
├── oh-package.json5
└── README.md
```

## 开发环境

- DevEco Studio 5.0+
- HarmonyOS SDK 5.0+
- Node.js 16+

## 使用方法

1. 使用 DevEco Studio 打开项目
2. 等待依赖安装完成
3. 连接鸿蒙设备或启动模拟器
4. 点击运行

## 后端配置

修改 `entry/src/main/ets/services/AIService.ets` 中的 `API_BASE_URL` 为实际的后端地址：

```typescript
const API_BASE_URL = 'https://your-api-domain.com/api/v1';
```

## 功能对应 iOS 版本

| iOS 功能 | 鸿蒙版状态 |
|---------|-----------|
| 职位管理 | ✅ 已实现 |
| 面试管理 | ✅ 已实现 |
| 日历视图 | ✅ 已实现 |
| AI 聊天 | ✅ 已实现 |
| AI 人格 | ✅ 已实现 |
| JD 解析 | ✅ 已实现 |
| 简历匹配 | ✅ 已实现 |
| 数据分析 | ✅ 已实现 |
| 简历管理 | ✅ 已实现 |
| 订阅 | ✅ 已实现（需接入华为 IAP） |
| CloudKit 同步 | ⏳ 待实现（需接入华为云服务） |
| MBTI 测试 | ⏳ 待实现 |
| PDF 导出 | ⏳ 待实现 |

## 待完成事项

1. **华为 IAP 集成**：订阅功能需要接入华为应用内购买
2. **云同步**：使用华为 AGC 替代 CloudKit
3. **推送通知**：接入华为 Push Kit
4. **日历集成**：接入系统日历
5. **文件预览**：简历预览功能
6. **MBTI 测试**：性格测试模块
7. **数据导入导出**：JSON 数据导入导出
