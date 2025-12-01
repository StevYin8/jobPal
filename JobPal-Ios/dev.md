# JobPal iOS 开发笔记

## AI 功能集成 (2025-12-01)

### 新增文件

#### Services
- `Services/UserIdentityManager.swift` - 匿名用户 ID 管理（Keychain）
- `Services/AIService.swift` - AI API 客户端

#### ViewModels
- `ViewModels/AIViewModel.swift` - AI 功能 ViewModel

#### Views/AI
- `Views/AI/JDParseView.swift` - JD 智能解析
- `Views/AI/JDMatchView.swift` - 简历匹配分析
- `Views/AI/InterviewParseView.swift` - 面试通知解析
- `Views/AI/AIUsageView.swift` - 使用量展示
- `Views/AI/AIParseForAddJobView.swift` - 新建职位时的 AI 解析

### 修改的文件
- `Views/Dashboard/AddJobView.swift` - 添加 AI 解析入口
- `Views/Dashboard/JobDetailView.swift` - 添加 AI 智能助手区块

### 后端配置
- 开发环境: `http://localhost:8000/api`
- 生产环境: 需要替换为实际部署地址

### TODO
- [ ] 在 Xcode 中添加新文件到项目
- [ ] 配置生产环境后端地址
- [ ] 测试 AI 功能
- [ ] 添加本地化字符串
