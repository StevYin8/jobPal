# AI 同意功能集成指南

## 概述

为了符合苹果 App Store 审核要求（Guidelines 5.1.1(i) 和 5.1.2(i)），我们添加了 AI 功能使用同意机制。

## 已完成的工作

### 1. 数据存储（DataManager.ets）

添加了以下字段和方法：

```typescript
// 字段
private _aiConsent: boolean = false;
private _aiConsentDate: string = '';

// Getter
get aiConsent(): boolean
get aiConsentDate(): string

// Setter
async setAIConsent(consent: boolean): Promise<void>

// 检查方法
shouldShowAIConsent(): boolean
```

### 2. 同意弹窗组件（AIConsentDialog.ets）

创建了自定义弹窗组件，包含：
- AI 服务提供商信息（阿里云通义千问）
- 发送的数据类型列表
- 数据安全说明
- 隐私政策链接
- 同意/不同意按钮

### 3. 设置页面集成（AccountSettingsPage.ets）

在账号设置页面添加了"AI 功能"部分，包含：
- AI 功能开关
- 授权状态和日期显示
- AI 服务提供商信息
- 隐私政策链接

## 如何在 AI 功能页面中集成

### 步骤 1：导入必要的组件

```typescript
import { dataManager } from '../../services/DataManager';
import { AIConsentDialog } from '../../components/AIConsentDialog';
```

### 步骤 2：添加状态变量

```typescript
@State showAIConsentDialog: boolean = false;
private aiConsentDialogController: CustomDialogController | null = null;
```

### 步骤 3：在 aboutToAppear 中检查同意状态

```typescript
aboutToAppear(): void {
  // 检查是否需要显示 AI 同意弹窗
  if (dataManager.shouldShowAIConsent()) {
    this.showAIConsentDialogFunc();
  }
}
```

### 步骤 4：创建显示弹窗的方法

```typescript
showAIConsentDialogFunc(): void {
  this.aiConsentDialogController = new CustomDialogController({
    builder: AIConsentDialog({
      onConsent: async (agreed: boolean) => {
        if (agreed) {
          // 用户同意，保存状态
          await dataManager.setAIConsent(true);
          // 继续执行 AI 功能
        } else {
          // 用户不同意，返回上一页或禁用 AI 功能
          router.back();
        }
      }
    }),
    autoCancel: false,  // 不允许点击外部关闭
    customStyle: true
  });
  
  this.aiConsentDialogController.open();
}
```

### 步骤 5：在 AI 功能调用前检查

```typescript
async callAIFunction(): Promise<void> {
  // 检查是否已同意
  if (!dataManager.aiConsent) {
    this.showAIConsentDialogFunc();
    return;
  }
  
  // 继续执行 AI 功能
  // ...
}
```

## 需要集成的页面列表

以下页面需要添加 AI 同意检查：

1. **AI 聊天页面**
   - 路径：`pages/ai/AIPersonaSelectionPage.ets`
   - 时机：进入页面时

2. **JD 解析页面**
   - 路径：`pages/ai/JDParsePage.ets`
   - 时机：点击解析按钮时

3. **简历优化页面**
   - 路径：`pages/ai/ResumeOptimizePage.ets`
   - 时机：点击优化按钮时

4. **JD 匹配页面**
   - 路径：`pages/ai/JDMatchPage.ets`
   - 时机：点击匹配按钮时

5. **AI 解析添加职位页面**
   - 路径：`pages/ai/AIParseForAddJobPage.ets`
   - 时机：点击解析按钮时

6. **AI 解析添加面试页面**
   - 路径：`pages/ai/AIParseForAddInterviewPage.ets`
   - 时机：点击解析按钮时

## 完整示例代码

```typescript
import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';
import { AIConsentDialog } from '../../components/AIConsentDialog';
import { aiService } from '../../services/AIService';

@Entry
@Component
struct AIFeaturePage {
  @State showAIConsentDialog: boolean = false;
  @State isProcessing: boolean = false;
  private aiConsentDialogController: CustomDialogController | null = null;

  aboutToAppear(): void {
    // 检查是否需要显示 AI 同意弹窗
    if (dataManager.shouldShowAIConsent()) {
      this.showAIConsentDialogFunc();
    }
  }

  showAIConsentDialogFunc(): void {
    this.aiConsentDialogController = new CustomDialogController({
      builder: AIConsentDialog({
        onConsent: async (agreed: boolean) => {
          if (agreed) {
            await dataManager.setAIConsent(true);
            // 用户同意后可以继续使用 AI 功能
          } else {
            // 用户不同意，返回上一页
            router.back();
          }
        }
      }),
      autoCancel: false,
      customStyle: true
    });
    
    this.aiConsentDialogController.open();
  }

  async handleAIAction(): Promise<void> {
    // 再次检查同意状态（以防用户在设置中撤销了同意）
    if (!dataManager.aiConsent) {
      this.showAIConsentDialogFunc();
      return;
    }

    // 执行 AI 功能
    this.isProcessing = true;
    try {
      const result = await aiService.sendMessage('your message');
      // 处理结果
    } catch (error) {
      // 处理错误
    } finally {
      this.isProcessing = false;
    }
  }

  build() {
    Column() {
      // 你的 UI 代码
      Button('使用 AI 功能')
        .onClick(() => {
          this.handleAIAction();
        })
    }
  }
}
```

## 注意事项

1. **首次使用检查**：在用户首次使用任何 AI 功能时显示同意弹窗
2. **持续检查**：在每次 AI 功能调用前检查同意状态，因为用户可能在设置中撤销了同意
3. **不可关闭**：同意弹窗设置 `autoCancel: false`，用户必须做出选择
4. **拒绝处理**：如果用户拒绝，应该返回上一页或禁用 AI 功能
5. **设置入口**：用户可以在"账号设置"中随时查看和修改 AI 同意状态

## 测试清单

- [ ] 首次使用 AI 功能时显示同意弹窗
- [ ] 点击"同意并继续"后可以正常使用 AI 功能
- [ ] 点击"不同意"后返回上一页或禁用功能
- [ ] 在设置中可以查看 AI 同意状态
- [ ] 在设置中可以关闭 AI 功能
- [ ] 关闭 AI 功能后，再次使用时会重新显示同意弹窗
- [ ] 同意日期正确显示
- [ ] 所有 AI 功能页面都已集成同意检查
