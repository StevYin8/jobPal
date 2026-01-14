# iOS 登录改进

## 修改内容

### 1. 未登录时不显示缓存的用户名

**修改文件**: `JobPal-Ios/JobPal/Views/Profile/ProfileView.swift`

- 修改了 `displayName` 计算属性
- 未登录时直接返回 `"user.default.name".localized`（"未名"）
- 不再显示 `profileManager.displayName` 的缓存值

### 2. 未登录时不允许使用 AI 界面

**修改文件**: `JobPal-Ios/JobPal/Views/AI/AIChatView.swift`

- 添加了 `@ObservedObject private var authService = AuthService.shared` 来监听登录状态
- 添加了 `showLoginPrompt` 状态变量
- 在 `body` 中添加登录状态检查：
  - 未登录时显示 `loginPromptView`（登录提示界面）
  - 已登录时显示 `mainChatView`（原有的聊天界面）
- 新增 `loginPromptView`：
  - 显示 AI 图标和提示信息
  - 提供登录按钮，点击后弹出登录界面
  - 使用渐变色和阴影效果，保持与应用整体设计一致

### 3. 本地化字符串

**修改文件**: 
- `JobPal-Ios/JobPal/zh-Hans.lproj/Localizable.strings`
- `JobPal-Ios/JobPal/en.lproj/Localizable.strings`

添加了以下本地化字符串：
- `ai.login.required.title` - "请先登录" / "Login Required"
- `ai.login.required.message` - AI 功能需要登录的说明文字

## 效果

1. **个人中心页面**：未登录时，用户名显示为"未名"，不会显示之前缓存的用户名
2. **AI 界面**：未登录时，显示精美的登录提示页面，引导用户登录后使用 AI 功能
3. **用户体验**：清晰地区分登录和未登录状态，避免用户混淆

## 测试建议

1. 退出登录后，检查个人中心页面是否显示"未名"
2. 退出登录后，点击 AI Tab，应该看到登录提示界面
3. 在登录提示界面点击登录按钮，应该弹出登录页面
4. 登录成功后，AI 界面应该正常显示聊天功能
