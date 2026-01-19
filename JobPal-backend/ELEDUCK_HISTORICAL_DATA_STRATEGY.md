# 电鸭历史数据获取策略

## 问题

Feed API 只返回最新 25 条帖子，无法直接获取历史数据（最近 3 个月）。

## 解决方案

### 方案 1：定期抓取 + 数据库积累（推荐）⭐

**原理**: 每小时抓取一次 Feed，将新帖子存入数据库，逐步积累历史数据。

**优点**:
- ✅ 简单稳定
- ✅ 无需 Playwright
- ✅ 可以获取完整历史
- ✅ 实时更新

**实现**:
```python
# 1. 每小时运行一次
schedule.every(1).hours.do(scrape_and_save)

# 2. 去重保存
async def scrape_and_save():
    scraper = EleduckScraper()
    jobs = await scraper.fetch_job_list()
    
    for job in jobs:
        # 检查是否已存在（通过 source_id）
        existing = db.query(Job).filter_by(
            source='eleduck',
            source_id=job.source_id
        ).first()
        
        if not existing:
            db.add(job)
    
    db.commit()
```

**时间线**:
- 1 天后: ~600 条帖子
- 1 周后: ~4,200 条帖子
- 1 个月后: ~18,000 条帖子
- 3 个月后: ~54,000 条帖子

### 方案 2：Playwright 滚动加载

**原理**: 使用浏览器自动化，模拟用户滚动页面，触发无限滚动加载。

**优点**:
- ✅ 可以一次性获取大量历史数据
- ✅ 不需要等待积累

**缺点**:
- ❌ 需要 Playwright
- ❌ 速度慢（每页 5-10 秒）
- ❌ 可能被反爬虫检测
- ❌ 维护成本高

**实现**:
```python
async def scrape_with_scroll(max_pages=10):
    async with async_playwright() as p:
        browser = await p.chromium.launch()
        page = await browser.new_page()
        await page.goto('https://eleduck.com/categories/1')
        
        jobs = []
        for i in range(max_pages):
            # 滚动到底部
            await page.evaluate('window.scrollTo(0, document.body.scrollHeight)')
            await page.wait_for_timeout(2000)
            
            # 提取当前页面的所有帖子
            posts = await extract_posts(page)
            jobs.extend(posts)
        
        await browser.close()
        return jobs
```

**预估时间**:
- 10 页: ~50 秒
- 50 页: ~4 分钟
- 100 页: ~8 分钟

### 方案 3：混合方案（最佳）⭐⭐⭐

**原理**: 首次使用 Playwright 获取历史数据，之后用 Feed API 定期更新。

**步骤**:
1. **首次运行**: 使用 Playwright 滚动加载，获取最近 3 个月数据
2. **日常运行**: 每小时用 Feed API 抓取最新 25 条
3. **数据库去重**: 通过 source_id 避免重复

**优点**:
- ✅ 快速获取历史数据
- ✅ 日常维护简单
- ✅ 成本低

## 推荐实施方案

### 立即行动（今天）

使用 **方案 1**，开始定期抓取：

```bash
# 1. 创建定时任务
crontab -e

# 2. 添加每小时执行
0 * * * * cd /path/to/JobPal-backend && python scrape_eleduck.py

# 3. 或使用 systemd timer
```

### 补充历史数据（可选）

如果需要立即获取历史数据，使用 **方案 2** 或 **方案 3**：

```python
# 一次性获取历史数据
python scrape_eleduck_history.py --pages 100
```

## 数据量估算

电鸭社区活跃度：
- 每天约 50-100 个新帖子
- 其中招聘帖约 20-40 个
- 3 个月约 1,800-3,600 个招聘帖

Feed API 覆盖：
- 每小时抓取: 覆盖 100% 新帖
- 每 2 小时抓取: 覆盖 95% 新帖
- 每 4 小时抓取: 覆盖 85% 新帖

## 实现代码

### 定期抓取脚本

```python
# scrape_eleduck.py
import asyncio
from datetime import datetime
from app.services.scraper.sources.eleduck import EleduckScraper
from app.database import SessionLocal
from app.models import JobListing

async def main():
    print(f"[{datetime.now()}] 开始抓取电鸭...")
    
    scraper = EleduckScraper()
    jobs = await scraper.fetch_job_list()
    await scraper.close()
    
    db = SessionLocal()
    new_count = 0
    
    try:
        for job in jobs:
            # 检查是否已存在
            existing = db.query(JobListing).filter_by(
                source='eleduck',
                source_id=job.source_id
            ).first()
            
            if not existing:
                db_job = JobListing(**job.dict())
                db.add(db_job)
                new_count += 1
        
        db.commit()
        print(f"✅ 新增 {new_count} 个职位")
    
    finally:
        db.close()

if __name__ == "__main__":
    asyncio.run(main())
```

### Crontab 配置

```bash
# 每小时执行
0 * * * * cd /path/to/JobPal-backend && /path/to/venv/bin/python scrape_eleduck.py >> /var/log/eleduck_scraper.log 2>&1
```

## 总结

| 方案 | 获取速度 | 维护成本 | 数据完整性 | 推荐度 |
|------|----------|----------|------------|--------|
| 方案 1 | 慢（需积累） | 低 | 高 | ⭐⭐⭐⭐ |
| 方案 2 | 快 | 高 | 中 | ⭐⭐ |
| 方案 3 | 快 | 中 | 高 | ⭐⭐⭐⭐⭐ |

**建议**: 
1. 立即启动方案 1（定期抓取）
2. 如需历史数据，补充运行方案 2（一次性）
3. 长期使用方案 1 维护
