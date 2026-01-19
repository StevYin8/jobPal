# 电鸭深度解析功能

## 功能概述

实现了电鸭招聘信息的深度解析功能，可以进入职位详情页提取完整的JD内容、联系方式、公司网站等信息。

## 主要改进

### 1. 新增深度解析功能

```python
# 浅层解析（快速，只从列表页提取）
jobs = await scraper.fetch_job_list(page=1, fetch_detail=False)

# 深度解析（慢速，进入详情页提取完整信息）
jobs = await scraper.fetch_job_list(page=1, fetch_detail=True)

# 或者单独解析某个职位
job_detail = await scraper.fetch_job_detail(job_url)
```

### 2. 提取的信息对比

#### 浅层解析（列表页）
- ✓ 标题
- ✓ URL
- ✓ 基本薪资（从标题提取）
- ✓ 简短描述（约100字符）
- ✗ 完整JD
- ✗ 联系方式
- ✗ 公司网站
- ✗ 申请链接

#### 深度解析（详情页）
- ✓ 完整标题
- ✓ URL
- ✓ 准确薪资
- ✓ 完整JD（1000-2000字符）
- ✓ 联系方式（邮箱、微信、电话、Telegram）
- ✓ 公司网站
- ✓ 申请链接
- ✓ 更准确的技能提取
- ✓ 城市信息
- ✓ 发布者信息

### 3. 联系方式提取

支持提取多种联系方式：

```python
# 邮箱
contact_email: "hr@example.com"

# 微信
contact_wechat: "wx123456"

# 电话
contact_phone: "13800138000"

# Telegram
contact_telegram: "username"

# 综合字符串
contact_info: "邮箱: hr@example.com | 微信: wx123456"
```

### 4. 提取规则

#### 邮箱
- 正则: `\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b`

#### 微信
- 模式: `微信：xxx`, `WeChat: xxx`, `wx: xxx`

#### 电话
- 正则: `1[3-9]\d{9}` (中国手机号)

#### Telegram
- 模式: `Telegram: @xxx`, `TG: @xxx`

#### 公司网站
- 从链接元素中查找包含"官网"、"网站"等关键词的链接
- 从文本中提取URL，排除常见的非公司网站

#### 申请链接
- 查找包含"申请"、"投递"、"应聘"等关键词的链接
- 从文本中提取申请相关的URL

## 测试结果

### 测试用例

```bash
python3 test_eleduck_detail.py
```

### 实际效果

**职位1: Android系统开发工程师**
- 标题: ✓ 完整提取
- 薪资: ✓ 20-45K
- 城市: ✓ 北京
- 远程: ✓ 是
- 技能: ✓ Docker, Linux, 高并发
- 描述: ✓ 1967字符（完整JD）

**职位2: Founding商务负责人**
- 标题: ✓ 完整提取
- 薪资: ✓ 20-40W
- 远程: ✓ 是
- 技能: ✓ Docker
- 描述: ✓ 1377字符（完整JD）

**职位3: 测试工程师**
- 标题: ✓ 完整提取
- 薪资: ✓ 4000-6000U
- 远程: ✓ 是
- 技能: ✓ Python, Java, JavaScript, TypeScript, Go
- 描述: ✓ 1617字符（完整JD）

## 性能考虑

### 速度对比

- **浅层解析**: ~3秒/页（25个职位）
- **深度解析**: ~3秒/职位（需要访问详情页）

### 建议使用场景

#### 使用浅层解析
- 快速浏览大量职位
- 初步筛选
- 定时批量抓取

#### 使用深度解析
- 需要完整JD内容
- 需要联系方式
- 用户查看职位详情时
- 高质量数据收集

### 混合策略

```python
# 1. 先浅层解析获取列表
jobs = await scraper.fetch_job_list(page=1, fetch_detail=False)

# 2. 筛选感兴趣的职位
interesting_jobs = [j for j in jobs if matches_criteria(j)]

# 3. 只对感兴趣的职位进行深度解析
for job in interesting_jobs:
    detailed_job = await scraper.fetch_job_detail(job.url)
    # 保存或处理详细信息
```

## 数据库字段映射

新增字段已添加到 `JobItem`:

```python
@dataclass
class JobItem:
    # ... 原有字段 ...
    
    # 联系方式
    contact_email: Optional[str] = None
    contact_phone: Optional[str] = None
    contact_wechat: Optional[str] = None
    contact_telegram: Optional[str] = None  # 新增
    contact_info: Optional[str] = None  # 综合字符串
    
    # 链接
    application_url: Optional[str] = None
    application_link: Optional[str] = None  # 别名
    company_website: Optional[str] = None  # 新增
```

## 使用示例

### 示例1: 批量抓取并深度解析

```python
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

async def scrape_with_details():
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 抓取前3页，每页深度解析
        all_jobs = []
        for page_num in range(1, 4):
            jobs = await scraper.fetch_job_list(
                page=page_num,
                fetch_detail=True  # 深度解析
            )
            all_jobs.extend(jobs)
            print(f"Page {page_num}: {len(jobs)} jobs")
        
        # 统计
        with_contact = sum(1 for j in all_jobs if j.contact_info)
        with_website = sum(1 for j in all_jobs if j.company_website)
        
        print(f"Total: {len(all_jobs)} jobs")
        print(f"With contact: {with_contact}")
        print(f"With website: {with_website}")
        
    finally:
        await scraper.close()
```

### 示例2: 选择性深度解析

```python
async def selective_deep_parse():
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 1. 快速获取列表
        jobs = await scraper.fetch_job_list(page=1, fetch_detail=False)
        
        # 2. 筛选高薪职位
        high_salary_jobs = [
            j for j in jobs 
            if j.salary_min and j.salary_min >= 20
        ]
        
        # 3. 只对高薪职位深度解析
        detailed_jobs = []
        for job in high_salary_jobs:
            detailed = await scraper.fetch_job_detail(job.url)
            if detailed:
                detailed_jobs.append(detailed)
        
        return detailed_jobs
        
    finally:
        await scraper.close()
```

## 相关文件

- `app/services/scraper/sources/eleduck_playwright.py` - 爬虫实现
- `app/services/scraper/base.py` - JobItem定义
- `test_eleduck_detail.py` - 测试脚本
- `check_eleduck_detail_page.py` - 页面结构检查工具

## 后续优化建议

1. **并发处理**: 使用asyncio并发访问多个详情页，提升速度
2. **缓存机制**: 对已解析的职位进行缓存，避免重复访问
3. **智能筛选**: 使用AI判断哪些职位值得深度解析
4. **增量更新**: 只对新职位或更新的职位进行深度解析
5. **错误重试**: 对解析失败的职位进行重试
6. **数据验证**: 验证提取的联系方式格式是否正确

## 总结

深度解析功能大幅提升了电鸭爬虫的数据质量：
- ✅ 完整JD内容（从100字符提升到1000-2000字符）
- ✅ 联系方式提取（邮箱、微信、电话、Telegram）
- ✅ 公司网站和申请链接
- ✅ 更准确的技能和城市信息
- ✅ 灵活的使用方式（浅层/深度/混合）

这使得JobPal能够为用户提供更完整、更有价值的职位信息。
