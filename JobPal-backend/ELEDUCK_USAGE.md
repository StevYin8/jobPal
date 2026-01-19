# 电鸭爬虫使用说明

## 快速开始

### 运行测试脚本

```bash
cd JobPal-backend
python3 tests/scraper/test_eleduck_playwright.py
```

### 菜单选项

```
选择要运行的测试:

  1. 测试电鸭列表解析（浅层，快速）
  2. 小规模深度解析测试（1-3页，提取完整JD）✨  ← 推荐
  3. 测试保存到数据库（小规模）
  
  ───────────────────────────────
  4. 🗓️  抓取最近 3 个月电鸭数据 ⚠️
  5. 📊 查询数据库中的电鸭职位
  6. 🔍 数据质量分析
  
  ───────────────────────────────
  7. 🤖 测试 JD 解析功能
  8. 📦 批量解析数据库中的 JD
  
  0. 退出
```

## 两种解析模式

### 1. 浅层解析（快速）

**特点**:
- 只从列表页提取信息
- 速度快（~3秒/页，25个职位）
- 信息不完整

**适用场景**:
- 快速浏览大量职位
- 初步筛选
- 定时批量抓取

**数据质量**:
- 标题: ✓ 有
- 公司: ✗ 大多数未知
- 城市: ✗ 很少
- 薪资: △ 部分（从标题提取）
- 技能: △ 很少
- 描述: △ 简短（~100字符）
- 联系方式: ✗ 无
- 公司网站: ✗ 无

### 2. 深度解析（推荐）

**特点**:
- 进入详情页提取完整信息
- 速度慢（~3秒/职位）
- 信息完整

**适用场景**:
- 需要完整JD内容
- 需要联系方式
- 用户查看职位详情时
- 高质量数据收集

**数据质量**:
- 标题: ✓ 完整
- 公司: △ 部分（从JD提取）
- 城市: ✓ 大部分有
- 薪资: ✓ 准确
- 技能: ✓ 丰富
- 描述: ✓ 完整（1000-2000字符）
- 联系方式: ✓ 有（邮箱、微信、电话、Telegram）
- 公司网站: ✓ 部分有
- 申请链接: ✓ 部分有

## 代码示例

### 示例1: 浅层解析

```python
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

async def quick_scrape():
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 快速抓取第1页（25个职位）
        jobs = await scraper.fetch_job_list(
            page=1,
            fetch_detail=False  # 浅层解析
        )
        
        print(f"找到 {len(jobs)} 个职位")
        for job in jobs:
            print(f"- {job.title}")
    
    finally:
        await scraper.close()
```

### 示例2: 深度解析

```python
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

async def deep_scrape():
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 深度解析第1页（25个职位，会较慢）
        jobs = await scraper.fetch_job_list(
            page=1,
            fetch_detail=True  # 深度解析
        )
        
        print(f"找到 {len(jobs)} 个职位")
        for job in jobs:
            print(f"\n职位: {job.title}")
            print(f"公司: {job.company}")
            print(f"薪资: {job.salary_raw}")
            print(f"描述长度: {len(job.description or '')} 字符")
            if job.contact_info:
                print(f"联系方式: {job.contact_info}")
    
    finally:
        await scraper.close()
```

### 示例3: 混合策略（推荐）

```python
async def smart_scrape():
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 1. 先浅层解析获取列表
        print("快速获取列表...")
        jobs = await scraper.fetch_job_list(page=1, fetch_detail=False)
        
        # 2. 筛选感兴趣的职位（例如：高薪、远程）
        interesting_jobs = [
            j for j in jobs 
            if (j.salary_min and j.salary_min >= 20) or j.is_remote
        ]
        
        print(f"筛选出 {len(interesting_jobs)} 个感兴趣的职位")
        
        # 3. 只对感兴趣的职位进行深度解析
        detailed_jobs = []
        for job in interesting_jobs:
            print(f"深度解析: {job.title[:30]}...")
            detailed = await scraper.fetch_job_detail(job.url)
            if detailed:
                detailed_jobs.append(detailed)
        
        return detailed_jobs
    
    finally:
        await scraper.close()
```

## 数据字段说明

### 基本字段
- `title`: 职位标题（已清理）
- `raw_title`: 原始标题
- `company`: 公司名称
- `url`: 职位链接
- `source`: 来源（"eleduck"）
- `source_id`: 来源ID

### 位置信息
- `city`: 城市
- `is_remote`: 是否远程
- `remote_type`: 远程类型

### 薪资信息
- `salary_min`: 最低薪资（千元/月）
- `salary_max`: 最高薪资（千元/月）
- `salary_raw`: 原始薪资文本

### 详细信息
- `description`: 完整JD内容
- `skills`: 技能列表
- `tags`: 标签列表

### 联系方式（深度解析）
- `contact_email`: 邮箱
- `contact_wechat`: 微信
- `contact_phone`: 电话
- `contact_telegram`: Telegram
- `contact_info`: 综合联系方式字符串

### 链接（深度解析）
- `company_website`: 公司网站
- `application_link`: 申请链接

### 发布信息
- `publisher_name`: 发布者
- `pub_date`: 发布时间

## 性能建议

### 速度对比

| 模式 | 速度 | 数据质量 | 适用场景 |
|------|------|----------|----------|
| 浅层解析 | ~3秒/页（25职位） | 低 | 快速浏览 |
| 深度解析 | ~3秒/职位 | 高 | 详细查看 |

### 优化建议

1. **批量抓取**: 使用浅层解析快速获取大量职位
2. **按需深度解析**: 只对用户感兴趣的职位进行深度解析
3. **缓存机制**: 对已解析的职位进行缓存
4. **并发处理**: 使用asyncio并发访问多个详情页
5. **增量更新**: 只对新职位或更新的职位进行深度解析

## 常见问题

### Q: 为什么公司名大多是"未知公司"？

A: 电鸭的职位标题格式不统一，很难从标题中提取公司名。需要进入详情页（深度解析）才能从JD中提取公司信息。

### Q: 为什么薪资信息很少？

A: 浅层解析只能从标题提取薪资，而很多标题不包含薪资。深度解析可以从完整JD中提取更多薪资信息。

### Q: 如何提高数据质量？

A: 使用深度解析（`fetch_detail=True`），或者使用混合策略：先浅层解析筛选，再深度解析感兴趣的职位。

### Q: 深度解析太慢怎么办？

A: 
1. 只对筛选后的职位进行深度解析
2. 使用并发处理（需要修改代码）
3. 在后台异步处理，不阻塞用户操作

### Q: 403 Forbidden错误？

A: 爬虫已经处理了这个问题，会先访问首页建立session。如果仍然出现，可能是访问频率过高，建议增加延迟。

## 相关文档

- `ELEDUCK_URL_FIX.md` - URL修复说明
- `ELEDUCK_DEEP_PARSING.md` - 深度解析功能详解
- `ELEDUCK_FILTER_FIX.md` - 过滤规则优化

## 总结

电鸭爬虫提供了两种解析模式：
- **浅层解析**: 快速但信息不完整
- **深度解析**: 慢速但信息完整

建议使用**混合策略**：先浅层解析快速获取列表，再对感兴趣的职位进行深度解析，这样可以在速度和数据质量之间取得平衡。
