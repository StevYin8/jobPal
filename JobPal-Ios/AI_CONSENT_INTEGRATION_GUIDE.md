# iOS AI 同意功能集成指南

## 概述

为了符合苹果 App Store 审核要求（Guidelines 5.1.1(i) 和 5.1.2(i)），我们在 iOS 版本中添加了 AI 功能使用同意机制。

## 已完成的工作

### 1. 数据存储（DataManager.swift）

添加了以下属性和方法：

```swift
// 属性
@Published var aiConsent: Bool
@Published var aiConsentDate: Date?

// 自动保存到 UserDefaults
// Key: "AIConsent" (Bool)
// Key: "AIConsentDate" (Date)
```

### 2. 同意弹窗视图（AIConsentView.swift）

创建了全屏弹窗视图，包含：
- ✅ AI 服务提供商名称：阿里云通义千问
- ✅ 发送的数据类型详细列表
- ✅ 数据安全说明（HTTPS 加密）
- ✅ 数据使用限制说明
- ✅ 阿里云隐私政策链接（可点击打开）
- ✅ 同意/不同意按钮
- ✅ 设置撤销说明

### 3. 同意提示视图（AIConsentRequiredView.swift）

创建了空状态视图，用于显示"需要同意 AI 条款"的提示：
- ✅ 友好的提示文案
- ✅ AI 功能列表展示
- ✅ 数据安全说明
- ✅ "查看并同意条款"按钮

### 4. AI 聊天页面集成（AIChatView.swift）

已完成集成：
- ✅ 检查登录状态
- ✅ 检查 AI 同意状态
- ✅ 未同意时显示 AIConsentRequiredView
- ✅ 点击按钮显示 AIConsentView
- ✅ 用户拒绝后保持在提示页面

### 5. 账号设置页面集成（AccountSettingsView.swift）

在账号设置页面添加"AI 功能"部分：
- ✅ AI 功能开关（Toggle）
- ✅ 授权状态和日期显示
- ✅ AI 服务提供商信息
- ✅ 查看隐私政策链接（可点击打开）
- ✅ 打开开关时显示同意弹窗
- ✅ 关闭开关时直接禁用

## 使用方式

### 在 AI 功能页面中集成

#### 方式 1：完整的三层检查（推荐用于主要 AI 页面）

```swift
import SwiftUI

struct YourAIFeatureView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var authService = AuthService.shared
    @State private var showAIConsentSheet = false
    
    var body: some View {
        if !authService.isLoggedIn {
            // 未登录提示
            loginPromptView
        } else if !dataManager.aiConsent {
            // 未同意 AI 条款提示
            AIConsentRequiredView {
                showAIConsentSheet = true
            }
            .sheet(isPresented: $showAIConsentSheet) {
                AIConsentView { agreed in
                    // 处理同意/拒绝
                }
                .environmentObject(dataManager)
            }
        } else {
            // 主要内容
            mainContentView
        }
    }
}
```

#### 方式 2：简单的弹窗检查（用于次要 AI 功能）

```swift
import SwiftUI

struct YourAIFeatureView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showAIConsentSheet = false
    
    var body: some View {
        mainContentView
            .onAppear {
                // 页面加载时检查
                if !dataManager.aiConsent {
                    showAIConsentSheet = true
                }
            }
            .sheet(isPresented: $showAIConsentSheet) {
                AIConsentView { agreed in
                    if !agreed {
                        // 用户拒绝，可以选择返回上一页
                        // dismiss()
                    }
                }
                .environmentObject(dataManager)
            }
    }
}
```

#### 方式 3：在 AI 功能调用前检查

```swift
func callAIFunction() {
    // 检查是否已同意
    guard dataManager.aiConsent else {
        showAIConsentSheet = true
        return
    }
    
    // 继续执行 AI 功能
    // ...
}
```

## 需要集成的页面列表

以下页面需要添加 AI 同意检查：

1. ✅ **AI 聊天页面** - `Views/AI/AIChatView.swift` - 已完成
2. ⚠️ **JD 解析页面** - 需要集成
3. ⚠️ **简历优化页面** - 需要集成
4. ⚠️ **JD 匹配页面** - 需要集成
5. ⚠️ **其他使用 AI 功能的页面** - 需要集成

## 文件清单

### 已创建的文件
1. `JobPal-Ios/JobPal/Views/AI/AIConsentView.swift` - 同意弹窗视图
2. `JobPal-Ios/JobPal/Views/AI/AIConsentRequiredView.swift` - 同意提示视图
3. `JobPal-Ios/AI_CONSENT_INTEGRATION_GUIDE.md` - 本文档

### 已修改的文件
1. `JobPal-Ios/JobPal/Services/DataManager.swift` - 添加 AI 同意状态存储
2. `JobPal-Ios/JobPal/Views/AI/AIChatView.swift` - 集成 AI 同意检查
3. `JobPal-Ios/JobPal/Views/Profile/AccountSettingsView.swift` - 添加 AI 功能设置

## 测试清单

- ✅ 首次使用 AI 功能时显示同意提示
- ✅ 点击"查看并同意条款"显示详细弹窗
- ✅ 点击"同意并继续"后可以正常使用 AI 功能
- ✅ 点击"不同意"后保持在提示页面
- ✅ 在设置中可以查看 AI 同意状态和日期
- ✅ 在设置中可以关闭 AI 功能
- ✅ 关闭后再次使用时重新显示提示
- ✅ 隐私政策链接可以正常打开
- ⚠️ 所有 AI 功能页面都已集成检查（待完成）

## 注意事项

1. **EnvironmentObject**: 确保在使用 `dataManager.aiConsent` 的视图中注入 `@EnvironmentObject var dataManager: DataManager`

2. **Sheet 显示**: AIConsentView 使用 `.sheet()` 显示，确保正确处理 dismiss

3. **用户体验**: 
   - 首次使用时显示友好的提示页面，而不是直接弹窗
   - 用户拒绝后不要强制退出，而是保持在提示页面
   - 在设置中提供清晰的管理入口

4. **隐私政策链接**: 使用 `UIApplication.shared.open(url)` 打开外部链接

5. **日期格式化**: 使用 `DateFormatter` 格式化同意日期显示

## 示例代码

### 完整的 AI 功能页面示例

```swift
import SwiftUI

struct ExampleAIFeatureView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var authService = AuthService.shared
    @State private var showAIConsentSheet = false
    @State private var isProcessing = false
    @State private var result: String?
    
    var body: some View {
        Group {
            if !authService.isLoggedIn {
                loginRequiredView
            } else if !dataManager.aiConsent {
                consentRequiredView
            } else {
                mainView
            }
        }
        .navigationTitle("AI 功能")
    }
    
    private var loginRequiredView: some View {
        VStack {
            Text("请先登录")
            Button("去登录") {
                // 显示登录页面
            }
        }
    }
    
    private var consentRequiredView: some View {
        AIConsentRequiredView {
            showAIConsentSheet = true
        }
        .sheet(isPresented: $showAIConsentSheet) {
            AIConsentView { agreed in
                // 同意后会自动更新 dataManager.aiConsent
            }
            .environmentObject(dataManager)
        }
    }
    
    private var mainView: some View {
        VStack {
            Text("AI 功能主界面")
            
            Button("使用 AI") {
                callAIFunction()
            }
            .disabled(isProcessing)
            
            if let result = result {
                Text(result)
            }
        }
    }
    
    private func callAIFunction() {
        // 再次检查（防止用户在设置中撤销了同意）
        guard dataManager.aiConsent else {
            showAIConsentSheet = true
            return
        }
        
        isProcessing = true
        // 调用 AI 服务
        // ...
        isProcessing = false
    }
}
```

## 下一步行动

1. ⚠️ 在其他 AI 功能页面中集成同意检查
2. ⚠️ 测试所有 AI 功能的同意流程
3. ⚠️ 确认所有隐私政策链接可以正常访问
4. ⚠️ 进行完整的用户体验测试

## 联系方式

如有问题，请联系：
- 邮箱：contact@stevyin.com
