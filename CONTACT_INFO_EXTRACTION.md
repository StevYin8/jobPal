# 联系方式提取和展示功能

## 更新概述

本次更新实现了职位描述（JD）中联系方式的自动提取和前端展示功能。

## 后端更新

### 1. 联系方式提取（已有功能增强）

后端已经有完整的联系方式提取功能（`app/services/contact_extractor.py`），支持：

- **邮箱提取**：
  - 标准格式邮箱
  - Base64 编码的邮箱
  - Cloudflare Email Protection 加密的邮箱
  
- **电话提取**：
  - 中国大陆手机号（13x-19x）
  - 固定电话（010-xxx, 0755-xxx）
  - 国际格式（+86 xxx）
  - 香港号码（+852 xxx）
  
- **微信号提取**：
  - 标准格式（微信：xxx）
  - WeChat ID 格式
  
- **其他信息**：
  - 公司地址
  - 官方投递链接

### 2. 数据库字段（已存在）

`jobs` 表已经包含联系方式字段：
- `contact_email` - 联系邮箱
- `contact_phone` - 联系电话
- `contact_wechat` - 微信号
- `company_address` - 公司地址
- `application_url` - 官方投递链接

### 3. Schema 更新

**修改文件**: `JobPal-backend/app/schemas/job.py`

在 `JobCreate` schema 中添加了联系方式字段，确保爬虫提取的联系方式能够保存到数据库：

```python
class JobCreate(JobBase):
    # ... 其他字段 ...
    
    # 联系方式（从 JD 中提取）
    contact_email: Optional[str] = Field(None, description="联系邮箱")
    contact_phone: Optional[str] = Field(None, description="联系电话")
    contact_wechat: Optional[str] = Field(None, description="微信号")
    application_url: Optional[str] = Field(None, description="官方投递链接")
    company_address: Optional[str] = Field(None, description="公司地址")
```

### 4. Pipeline 更新

**修改文件**: `JobPal-backend/app/services/scraper/pipeline.py`

在爬虫 pipeline 中，确保 JD 解析后的联系方式被保存：

```python
# Parse JD if enabled and description exists
if self.parse_jd and self.jd_parser and job_dict.get("description"):
    parse_result = self.jd_parser.parse_jd(...)
    
    # Add contact info and other extracted fields
    job_dict["contact_email"] = parse_result.get("contact_email")
    job_dict["contact_phone"] = parse_result.get("contact_phone")
    job_dict["contact_wechat"] = parse_result.get("contact_wechat")
    job_dict["company_address"] = parse_result.get("company_address")
    # ...
```

### 5. API 响应（已包含）

`JobResponse` schema 已经包含联系方式字段，API 会自动返回这些信息。

## iOS 前端更新

### 1. 模型更新（已完成）

`JobListingDetail` 模型已经包含联系方式字段：
- `contactEmail`
- `contactPhone`
- `contactWechat`
- `applicationUrl`
- `companyAddress`

### 2. 详情页面更新

**修改文件**: `JobPal-Ios/JobPal/Views/Explore/JobListingDetailView.swift`

#### 2.1 联系方式展示（已有）

职位详情页面已经有 `contactSection` 来展示联系方式，支持：
- 邮箱（可复制）
- 电话（可复制）
- 微信（可复制）
- 公司地址（可复制）
- 申请链接（可点击）

#### 2.2 JD 描述区域可复制（新增）

为职位描述区域添加了"复制全文"和"复制"按钮：

**linkableDescriptionSection**（支持超链接的描述）：
```swift
HStack {
    Text(title)
    Spacer()
    Button(action: {
        UIPasteboard.general.string = content
        // 触觉反馈
    }) {
        HStack(spacing: 4) {
            Image(systemName: "doc.on.doc")
            Text("复制全文")
        }
        // 样式...
    }
}
```

**descriptionSection**（普通描述）：
```swift
HStack {
    Text(title)
    Spacer()
    Button(action: {
        UIPasteboard.general.string = content
        // 触觉反馈
    }) {
        HStack(spacing: 4) {
            Image(systemName: "doc.on.doc")
            Text("复制")
        }
        // 样式...
    }
}
```

## 测试

### 后端测试

运行测试脚本验证联系方式提取功能：

```bash
cd JobPal-backend
python test_contact_extraction.py
```

测试用例包括：
1. 标准格式的邮箱和微信
2. 电话号码提取
3. Base64 编码的邮箱
4. 公司地址提取
5. V2EX 格式的联系方式

### 前端测试

1. 打开 iOS 应用
2. 进入职位详情页面
3. 验证：
   - 联系方式区域显示邮箱、电话、微信等信息
   - 点击复制按钮可以复制单个联系方式
   - 职位描述区域有"复制全文"按钮
   - 点击"复制全文"可以复制整个 JD

## 数据流程

```
1. 爬虫抓取职位 → 原始 JD 文本
                    ↓
2. JD Parser 解析 → 提取联系方式（邮箱、电话、微信、地址）
                    ↓
3. Pipeline 保存 → 联系方式字段写入数据库
                    ↓
4. API 返回 → 包含联系方式的职位详情
                    ↓
5. iOS 展示 → 联系方式区域 + 可复制的 JD 描述
```

## 注意事项

1. **隐私保护**：联系方式从公开的职位描述中提取，不涉及隐私问题
2. **数据准确性**：提取算法支持多种格式，但可能存在误判，建议用户核对
3. **Base64 解码**：支持常见的 Base64 编码格式，用于反爬虫的邮箱
4. **Cloudflare 保护**：支持解密 Cloudflare Email Protection 加密的邮箱

## 未来优化

1. 添加 Toast 提示，显示"复制成功"
2. 支持更多联系方式格式（QQ、Telegram 等）
3. 添加联系方式验证（邮箱格式、电话号码格式）
4. 支持一键复制所有联系方式

## 相关文件

### 后端
- `app/services/contact_extractor.py` - 联系方式提取器
- `app/services/jd_parser.py` - JD 解析器
- `app/services/scraper/pipeline.py` - 爬虫 pipeline
- `app/schemas/job.py` - 数据模型
- `app/models/job.py` - 数据库模型
- `test_contact_extraction.py` - 测试脚本

### iOS
- `JobPal-Ios/JobPal/Views/Explore/JobListingDetailView.swift` - 职位详情页面
- `JobPal-Ios/JobPal/Models/JobListing.swift` - 数据模型
