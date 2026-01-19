# 联系方式功能 - 快速参考

## 快速测试

### 1. 测试后端联系方式提取

```bash
# 进入后端目录
cd JobPal-backend

# 运行测试脚本
python3 test_contact_extraction.py

# 或者测试 Schema 更新
python3 test_schema_update.py
```

### 2. 测试爬虫

```bash
# 手动触发爬虫（会自动提取联系方式）
curl -X POST http://localhost:8000/api/jobs/scheduler/trigger

# 查看最新职位的联系方式
curl http://localhost:8000/api/jobs/1 | jq '.contact_email, .contact_phone, .contact_wechat'
```

### 3. 测试 iOS 应用

1. 打开 Xcode，运行 JobPal iOS 应用
2. 进入"探索"页面，点击任意职位
3. 滚动到"联系方式"区域，验证显示
4. 点击"复制全文"按钮，验证复制功能
5. 粘贴到备忘录，确认内容正确

## 关键代码位置

### 后端

**联系方式提取**：
```python
# app/services/contact_extractor.py
extractor = get_contact_extractor()
contacts = extractor.extract_all_contacts(jd_text)
# 返回: {contact_email, contact_phone, contact_wechat}
```

**JD 解析**：
```python
# app/services/jd_parser.py
parser = get_jd_parser()
result = parser.parse_jd(jd_text)
# 返回: {company_intro, job_requirements, job_responsibilities, 
#        contact_email, contact_phone, contact_wechat, company_address, ...}
```

**爬虫 Pipeline**：
```python
# app/services/scraper/pipeline.py
# 在 _run_scraper_internal 方法中
parse_result = self.jd_parser.parse_jd(job_dict["description"])
job_dict["contact_email"] = parse_result.get("contact_email")
job_dict["contact_phone"] = parse_result.get("contact_phone")
# ...
```

### iOS

**联系方式展示**：
```swift
// JobPal-Ios/JobPal/Views/Explore/JobListingDetailView.swift
private func contactSection(_ job: JobListingDetail) -> some View {
    // 显示邮箱、电话、微信、地址、申请链接
    // 每个都有复制按钮
}
```

**复制功能**：
```swift
Button(action: {
    UIPasteboard.general.string = content
    let generator = UIImpactFeedbackGenerator(style: .light)
    generator.impactOccurred()
}) {
    HStack(spacing: 4) {
        Image(systemName: "doc.on.doc")
        Text("复制全文")
    }
    // 样式...
}
```

## 数据库字段

```sql
-- jobs 表中的联系方式字段
contact_email VARCHAR(255)      -- 联系邮箱
contact_phone VARCHAR(50)       -- 联系电话
contact_wechat VARCHAR(100)     -- 微信号
company_address VARCHAR(500)    -- 公司地址
application_url VARCHAR(1024)   -- 官方投递链接
```

## API 响应示例

```json
{
  "id": 123,
  "title": "Python 后端工程师",
  "company": "某科技公司",
  "description": "我们需要一名优秀的 Python 工程师...",
  "contact_email": "hr@example.com",
  "contact_phone": "13800138000",
  "contact_wechat": "tech_hr_2024",
  "company_address": "北京市朝阳区望京SOHO T3座 10层",
  "application_url": "https://example.com/apply/123"
}
```

## 常见问题

### Q1: 为什么有些职位没有联系方式？

A: 联系方式是从 JD 描述中自动提取的，如果 JD 中没有明确的联系方式，则字段为 `null`。

### Q2: 联系方式提取的准确率如何？

A: 支持多种格式（标准格式、Base64、Cloudflare 加密），准确率较高，但可能存在误判。建议用户核对。

### Q3: 如何重新解析现有职位的联系方式？

A: 运行批量解析脚本：
```bash
cd JobPal-backend
python3 scripts/batch_parse_existing_jds.py
```

### Q4: iOS 复制功能不工作？

A: 检查：
1. 是否有内容可复制（content 不为空）
2. 是否有权限访问剪贴板
3. 查看 Xcode 控制台是否有错误

### Q5: 如何添加更多联系方式类型（如 QQ、Telegram）？

A: 修改 `app/services/contact_extractor.py`，添加新的正则表达式模式和提取方法。

## 支持的联系方式格式

### 邮箱
- 标准格式：`hr@example.com`
- Base64 编码：`aHJAZXhhbXBsZS5jb20=`
- Cloudflare 加密：`data-cfemail="..."`

### 电话
- 手机号：`13800138000`
- 带分隔符：`138-0013-8000`, `138 0013 8000`
- 固定电话：`010-12345678`
- 国际格式：`+86 138 0013 8000`

### 微信
- 标准格式：`微信：tech_hr_2024`
- WeChat ID：`WeChat: john_doe_123`
- 独立微信号：`tech_hr_2024`（需要上下文）

### 地址
- 完整地址：`北京市朝阳区望京SOHO T3座 10层`
- 工作地点：`工作地点：深圳市南山区`
- Base 格式：`base 在北京`

## 相关命令

```bash
# 检查 Python 语法
python3 -m py_compile app/schemas/job.py
python3 -m py_compile app/services/scraper/pipeline.py

# 运行后端服务器
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# 查看数据库中的联系方式
sqlite3 jobpal.db "SELECT id, title, contact_email, contact_phone FROM jobs WHERE contact_email IS NOT NULL LIMIT 10;"

# 运行 iOS 应用
open JobPal-Ios/JobPal.xcodeproj
# 然后在 Xcode 中按 Cmd+R 运行
```

## 更新日志

- **2026-01-19**: 初始实现
  - 后端：添加联系方式字段到 JobCreate schema
  - 后端：确保 pipeline 保存联系方式
  - iOS：添加 JD 描述复制功能
  - 文档：创建功能文档和快速参考
