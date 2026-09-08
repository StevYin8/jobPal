# JobPal 求职记

JobPal 是一款用于管理求职流程的 iOS 应用，使用 SwiftUI 开发。它可以帮助求职者跟踪职位申请、管理面试计划，并提供数据分析功能。

## 功能特点

- 仪表盘：查看所有申请职位，按状态筛选
- 日历：管理面试日程，提供日期视图
- 数据分析：查看申请和面试统计数据，包括申请数量、响应率和录用率
- 简历管理：管理多版本简历，并将简历内容重新解析到职业档案
- 个人中心：用户资料管理和应用设置

## 页面结构

应用包含以下主要页面：

1. **仪表盘 (Dashboard)**
   - 职位列表
   - 状态过滤器
   - 添加新职位按钮

2. **职位详情 (Job Detail)**
   - 公司和职位信息
   - 申请进度
   - 面试记录
   - 职位描述和要求
   - 个人备注

3. **日历 (Calendar)**
   - 月视图日历
   - 当日面试列表
   - 添加面试按钮

4. **面试详情 (Interview Detail)**
   - 面试信息
   - 时间和地点
   - 准备事项
   - 面试反馈

5. **数据分析 (Analytics)**
   - 申请和面试统计
   - 响应率和录用率
   - 职位状态分布
   - 面试类型分布

6. **个人中心 (Profile)**
   - 用户资料
   - 功能菜单
   - 设置选项

## 项目结构

项目使用 MVVM 架构组织代码：

```
JobPal/
├── Models/                  # 数据模型
│   ├── Job.swift            # 职位模型
│   ├── Interview.swift      # 面试模型
│   └── DataManager.swift    # 数据管理器
│
├── Views/                   # 视图组件
│   ├── Dashboard/           # 仪表盘相关视图
│   │   ├── DashboardView.swift
│   │   ├── JobCardView.swift
│   │   ├── JobDetailView.swift
│   │   └── AddJobView.swift
│   │
│   ├── Calendar/            # 日历相关视图
│   │   ├── CalendarView.swift
│   │   └── CalendarGridView.swift
│   │
│   ├── Interviews/          # 面试相关视图
│   │   ├── InterviewDetailView.swift
│   │   └── AddInterviewView.swift
│   │
│   ├── Analytics/           # 数据分析视图
│   │   └── AnalyticsView.swift
│   │
│   └── Profile/             # 个人中心视图
│       └── ProfileView.swift
│
├── MainTabView.swift        # 主标签视图（底部导航）
└── JobPalApp.swift          # 应用入口
```

## 运行要求

- iOS 14.0 或更高版本
- Xcode 12.0 或更高版本
- Swift 5.3 或更高版本

## 如何运行

1. 克隆项目到本地
2. 在 Xcode 中打开 JobPal.xcodeproj
3. 选择目标设备(如 iPhone 12)
4. 点击运行按钮或按下 Cmd+R

## 未来计划

- 添加数据同步功能
- 继续完善简历与职业档案联动
- 添加职位搜索功能
- 提供更多数据分析图表
- 支持面试提醒 
