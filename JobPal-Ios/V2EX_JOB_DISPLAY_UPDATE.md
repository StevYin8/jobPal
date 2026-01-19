# V2EX 职位展示优化 + 联系方式展示

## 修改内容

1. 针对 V2EX 来源的职位，优化了职位详情页面的展示方式，使其更简洁
2. 为所有职位添加了联系方式展示区域（包括邮箱、电话、微信、地址、申请链接）
3. 修复了超链接第一个字符不变蓝的问题

## 主要变更

### 1. iOS 模型更新 (`JobListing.swift`)

添加了联系方式字段：
- `contactEmail`: 联系邮箱
- `contactPhone`: 联系电话
- `contactWechat`: 微信号
- `applicationUrl`: 官方投递链接
- `companyAddress`: 公司地址

添加了辅助属性：
- `isV2EX`: 判断是否为 V2EX 来源
- `hasContactInfo`: 判断是否有联系方式（包括地址）

### 2. iOS 详情页面更新 (`JobListingDetailView.swift`)

#### V2EX 职位特殊展示逻辑

V2EX 来源的职位只展示以下内容：
1. **基本信息**：职位名称、公司、薪资、地点等
2. **职位描述**：支持超链接点击
3. **技能要求**：技能标签列表
4. **联系方式**：可复制的联系信息

**不展示**：
- 公司信息（公司规模、行业、融资阶段等）
- 岗位职责（结构化字段）
- 任职要求（结构化字段）
- 福利待遇

#### 其他来源职位

其他来源的职位会展示完整信息，包括：
1. 基本信息
2. 岗位职责 / 职位描述（根据数据完整性决定）
3. 技能要求
4. 福利待遇
5. **联系方式**（新增，如果有的话）
6. 公司信息

#### 新增组件

1. **LinkableTextView**（已修复）
   - 自动检测文本中的 URL
   - 将 URL 转换为可点击的超链接
   - 使用蓝色文字和下划线样式
   - **修复**：使用 `range(of:)` 方法正确定位 URL 范围，确保第一个字符也变蓝

2. **CopyableContactRow**
   - 显示联系方式（邮箱、电话、微信、地址）
   - 点击复制按钮可复制内容
   - 显示"已复制"提示（1.5秒后自动消失）
   - 触觉反馈
   - 支持的图标：
     - 邮箱：`envelope.fill`
     - 电话：`phone.fill`
     - 微信：`message.fill`
     - 地址：`mappin.circle.fill`

3. **ContactLinkRow**
   - 显示申请链接
   - 点击直接打开链接
   - 蓝色文字和下划线样式
   - 带外部链接图标

### 3. 后端 Schema 更新 (`job.py`)

在 `JobResponse` 中添加了联系方式字段：
- `contact_email`
- `contact_phone`
- `contact_wechat`
- `application_url`
- `company_address`

## 用户体验改进

1. **简洁展示**：V2EX 职位通常是个人或小团队发布，不需要展示复杂的公司信息
2. **超链接支持**：description 中的网站可以直接点击访问（已修复第一个字符不变蓝的问题）
3. **快速联系**：联系方式可以一键复制，方便用户快速联系
4. **视觉反馈**：复制操作有明确的视觉和触觉反馈
5. **统一体验**：所有职位都可以展示联系方式，不仅限于 V2EX

## 技术实现

### URL 检测（已修复）

使用 `NSDataDetector` 自动检测文本中的 URL：
```swift
let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
let nsString = text as NSString
let matches = detector?.matches(in: text, options: [], range: NSRange(location: 0, length: nsString.length))
```

### 超链接样式（已修复）

使用 `AttributedString.range(of:)` 方法正确定位 URL 范围：
```swift
if let attributedRange = attributedString.range(of: urlText) {
    attributedString[attributedRange].foregroundColor = Color.primaryAccent
    attributedString[attributedRange].underlineStyle = .single
    attributedString[attributedRange].link = url
}
```

这样可以确保整个 URL（包括第一个字符）都正确应用样式。

### 复制功能

使用 `UIPasteboard` 实现复制：
```swift
UIPasteboard.general.string = value
```

### 联系方式展示逻辑

使用条件变量跟踪是否已有内容，动态添加分隔线：
```swift
var hasContent = false

if let email = job.contactEmail {
    CopyableContactRow(icon: "envelope.fill", label: "邮箱", value: email)
    hasContent = true
}

if let phone = job.contactPhone {
    if hasContent {
        Divider().padding(.leading, 16)
    }
    CopyableContactRow(icon: "phone.fill", label: "电话", value: phone)
    hasContent = true
}
```

## UI 设计

### 联系方式卡片

- 标题：16pt 半粗体，主文本颜色
- 背景：次要背景色，12pt 圆角
- 每行包含：图标（24pt 宽）、标签、值、复制按钮
- 行间分隔线：左侧留 16pt 边距
- 图标颜色：主题色
- 复制按钮：文档图标，主题色

### 复制提示

- 文字："已复制"
- 样式：12pt 白色文字，黑色半透明背景（0.8 透明度）
- 圆角：8pt
- 显示时长：1.5 秒
- 动画：淡入淡出

### 申请链接

- 显示完整 URL（单行，超出省略）
- 蓝色文字 + 下划线
- 右侧带外部链接图标（箭头向右上）

## 后续优化建议

1. ✅ 为所有来源的职位添加联系方式展示
2. 考虑添加"一键拨号"功能（点击电话号码直接拨打）
3. 考虑添加"添加到通讯录"功能
4. 考虑添加邮件客户端快速打开功能（点击邮箱直接打开邮件应用）
5. 考虑为地址添加地图导航功能
