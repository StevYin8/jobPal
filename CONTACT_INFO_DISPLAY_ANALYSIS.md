# iOS 联系方式显示问题分析

## 问题描述
iOS 端职位详情页面没有显示联系人、官网、公司地址等信息。

## 原因分析

### 1. 代码层面 ✅ 正常
- **iOS 模型定义**：`JobListingDetail` 已包含所有联系方式字段
  - `contactEmail`
  - `contactPhone`
  - `contactWechat`
  - `applicationUrl`
  - `companyAddress`

- **后端 API Schema**：`JobResponse` 已包含所有字段
  - `contact_email`
  - `contact_phone`
  - `contact_wechat`
  - `application_url`
  - `company_address`

- **iOS 显示逻辑**：`JobListingDetailView` 已实现 `contactSection` 函数
  - 会检查 `job.hasContactInfo` 属性
  - 如果有联系方式，会显示联系方式区块

### 2. 数据层面 ❌ 可能的问题

**问题所在**：数据库中的职位记录可能没有联系方式数据

可能原因：
1. 爬虫抓取时没有提取联系方式
2. JD 解析器没有正确提取联系方式
3. 数据库中的旧数据没有这些字段的值

### 3. 显示条件

iOS 端的显示逻辑：
```swift
// 是否有联系方式
var hasContactInfo: Bool {
    return contactEmail != nil || contactPhone != nil || 
           contactWechat != nil || applicationUrl != nil || 
           companyAddress != nil
}

// 只有当 hasContactInfo 为 true 时才显示联系方式区块
if job.hasContactInfo {
    contactSection(job)
}
```

## 解决方案

### 方案 1：检查数据库数据
运行以下 SQL 查询，检查是否有联系方式数据：

```sql
SELECT 
    id, title, company,
    contact_email, contact_phone, contact_wechat,
    application_url, company_address
FROM jobs 
WHERE is_active = 1
LIMIT 20;
```

### 方案 2：重新解析现有职位
如果数据库中没有联系方式，需要重新解析：

```bash
cd JobPal-backend
python reparse_all_jds.py
```

### 方案 3：测试特定职位
在 iOS 端测试一个已知有联系方式的职位 ID，查看 API 返回的数据。

## 验证步骤

1. **检查后端 API 返回**
   ```bash
   curl http://localhost:8000/api/jobs/1
   ```
   查看返回的 JSON 中是否包含联系方式字段

2. **检查 iOS 网络请求**
   在 Xcode 中查看网络请求的响应数据

3. **检查 iOS 解析**
   在 `JobListingDetailView` 的 `loadJobDetail()` 函数中添加断点，查看 `job` 对象的值

## 建议

由于联系方式数据是从 JD 描述中提取的，建议：
1. 确保后端的 `contact_extractor.py` 正常工作
2. 重新运行爬虫或重新解析现有数据
3. 在 iOS 端添加调试日志，确认数据是否正确接收
