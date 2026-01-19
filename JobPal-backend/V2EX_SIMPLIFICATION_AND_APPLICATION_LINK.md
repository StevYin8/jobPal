# V2EX 简化处理 + 官方投递链接提取

## 改动概述

根据用户需求，对 V2EX 职位进行了以下简化处理：

1. **禁用岗位拆分** - V2EX 职位不再拆分成多个岗位
2. **禁用 JD 解析** - 不再拆分成 company_intro、job_requirements、job_responsibilities
3. **添加官方投递链接提取** - 从 JD 中提取官方申请链接
4. **iOS 客户端简化显示** - V2EX 职位只显示 description

## 修改内容

### 1. 数据库模型 (Job Model)

**文件**: `app/models/job.py`

添加新字段：
```python
application_url = Column(String(1024), nullable=True, comment="官方投递链接")
```

**数据库迁移**:
```bash
mysql -u root -p jobpal < migrations/add_application_url.sql
```

### 2. JobItem 数据类

**文件**: `app/services/scraper/base.py`

添加字段：
```python
application_url: Optional[str] = None  # 官方投递链接
```

更新 `to_dict()` 方法包含 `application_url`。

### 3. 官方投递链接提取器

**新文件**: `app/services/application_link_extractor.py`

功能：
- 从 JD 中提取官方投递链接
- 支持多种链接类型：
  - 招聘平台（Boss直聘、拉勾、猎聘等）
  - 申请表单（金数据、问卷星、Typeform等）
  - ATS 系统（Greenhouse、Lever等）
  - 公司招聘页面

使用方法：
```python
from app.services.application_link_extractor import get_application_link_extractor

extractor = get_application_link_extractor()
application_url = extractor.extract_application_link(description)
```

### 4. V2EX 爬虫修改

**文件**: `app/services/scraper/sources/v2ex.py`

**修改前**:
```python
# 阶段5: 解析 JD（拆分成结构化字段）
jd_parser = get_jd_parser()
parse_result = jd_parser.parse_jd(...)
detail.company_intro = parse_result.get("company_intro")
detail.job_requirements = parse_result.get("job_requirements")
detail.job_responsibilities = parse_result.get("job_responsibilities")

# 阶段6: 多岗位检测与拆分
multi_detector = get_multi_position_detector()
if multi_detector.detect_multiple_positions(detail.description):
    positions = multi_detector.split_positions(...)
    # 拆分成多个 JobItem
```

**修改后**:
```python
# 阶段5: 提取官方投递链接（不再解析 JD）
link_extractor = get_application_link_extractor()
application_url = link_extractor.extract_application_link(detail.description)
if application_url:
    detail.application_url = application_url

# 阶段6: 不再拆分多岗位
jobs_to_add = [detail]  # 保持原样
```

### 5. iOS 客户端修改

**文件**: `JobPal-Ios/JobPal/Views/Explore/JobListingDetailView.swift`

**修改前**:
```swift
let showStructuredInfo = hasResponsibilities && hasRequirements && hasCompanyInfo

if showStructuredInfo {
    // 显示结构化信息
} else {
    // 显示职位描述
}
```

**修改后**:
```swift
let isV2EX = job.source.lowercased() == "v2ex"
let showStructuredInfo = !isV2EX && hasResponsibilities && hasRequirements && hasCompanyInfo

if showStructuredInfo {
    // 显示结构化信息（非 V2EX）
} else {
    // 显示职位描述（V2EX 或其他来源没有完整结构化信息时）
}
```

## 效果对比

### 修改前

**V2EX 职位 ID 461**:
- 被拆分成 3 个职位：
  1. 资深研发经理 (ID: 461_pos1)
  2. 全栈/服务端 (ID: 461_pos2)
  3. 客户端 (ID: 461_pos3)
- 每个职位有 company_intro、job_requirements、job_responsibilities
- iOS 显示结构化信息

### 修改后

**V2EX 职位 ID 461**:
- 保持为 1 个职位
- 标题：`资深研发负责人 / Tech Lead / 全栈 / 偏后端工程师 / iOS / Android 工程师`
- 只有 description 字段（完整的原始 JD）
- 提取到 application_url: `china.hiring.team@gmail.com`（如果有链接）
- iOS 只显示 description

## 优势

1. **简化数据结构** - 一个帖子就是一个职位，更符合 V2EX 的实际情况
2. **保留完整信息** - 不拆分 JD，用户可以看到完整的原始内容
3. **提高准确性** - 避免多岗位检测误判
4. **提升用户体验** - iOS 客户端显示更简洁
5. **官方投递链接** - 方便用户直接申请

## 测试

### 1. 测试官方投递链接提取

```python
from app.services.application_link_extractor import get_application_link_extractor

extractor = get_application_link_extractor()

# 测试用例
test_cases = [
    "投递邮箱：jobs@example.com",
    "申请链接：https://jinshuju.net/f/abc123",
    "Boss直聘：https://www.zhipin.com/job_detail/123.html",
    "公司招聘页：https://company.com/careers/engineer",
]

for desc in test_cases:
    url = extractor.extract_application_link(desc)
    print(f"Input: {desc[:50]}...")
    print(f"Output: {url}\n")
```

### 2. 测试 V2EX 爬虫

```bash
cd JobPal-backend
python3 -m tests.test_scraper
# 选择选项 11: 爬取最近 3 个月的 V2EX 职位
```

验证：
- ✅ 职位不再被拆分
- ✅ description 字段包含完整 JD
- ✅ company_intro、job_requirements、job_responsibilities 为空
- ✅ application_url 字段有值（如果 JD 中有链接）

### 3. 测试 iOS 客户端

1. 打开 V2EX 职位详情
2. 验证只显示 "职位描述" 区块
3. 验证不显示 "岗位职责"、"任职要求" 区块

## 数据库迁移

```bash
# 1. 添加 application_url 字段
cd JobPal-backend
mysql -u root -p jobpal < migrations/add_application_url.sql

# 2. 验证字段已添加
mysql -u root -p jobpal -e "DESCRIBE jobs;"

# 3. 重新爬取 V2EX 职位（可选）
python3 -m tests.test_scraper
# 选择选项 11
```

## 回滚方案

如果需要恢复原来的行为：

1. **恢复 JD 解析**:
   - 在 `v2ex.py` 中取消注释 JD 解析代码
   - 注释掉官方投递链接提取代码

2. **恢复多岗位拆分**:
   - 在 `v2ex.py` 中取消注释多岗位检测代码
   - 注释掉 `jobs_to_add = [detail]`

3. **恢复 iOS 显示**:
   - 移除 `let isV2EX = ...` 判断
   - 恢复原来的 `showStructuredInfo` 逻辑

## 相关文件

- `app/models/job.py` - Job 模型
- `app/services/scraper/base.py` - JobItem 数据类
- `app/services/application_link_extractor.py` - 官方投递链接提取器（新增）
- `app/services/scraper/sources/v2ex.py` - V2EX 爬虫
- `JobPal-Ios/JobPal/Views/Explore/JobListingDetailView.swift` - iOS 职位详情页
- `migrations/add_application_url.sql` - 数据库迁移脚本（新增）

## 注意事项

1. **数据库迁移必须先执行** - 否则保存职位时会报错
2. **已有数据不受影响** - 只影响新爬取的职位
3. **其他来源不受影响** - Boss直聘、拉勾等仍然使用原来的逻辑
4. **application_url 可为空** - 如果 JD 中没有链接，字段为 NULL
