# 电鸭爬虫完整使用指南

## 🎯 目标

获取电鸭社区最近 3 个月的所有招聘信息

## 📋 两种方案

### 方案 A：Feed API（推荐日常使用）

**特点**:
- ✅ 简单快速（< 1 秒）
- ✅ 无需 Playwright
- ✅ 稳定可靠
- ❌ 仅最新 25 条

**使用场景**: 定期更新，保持数据新鲜

### 方案 B：Playwright 滚动加载（获取历史数据）

**特点**:
- ✅ 可获取大量历史数据
- ✅ 支持滚动加载
- ❌ 需要 Chromium（已安装）
- ❌ 速度较慢（~5秒/30条）

**使用场景**: 首次运行，补充历史数据

## 🚀 快速开始

### 步骤 1：获取历史数据（首次运行）

```bash
# 获取约 300 条帖子（10 次滚动）
python scrape_eleduck_history.py --scrolls 10

# 获取约 900 条帖子（30 次滚动，约 3 个月数据）
python scrape_eleduck_history.py --scrolls 30

# 仅测试，不保存数据库
python scrape_eleduck_history.py --scrolls 5 --no-save
```

**预计时间**:
- 10 次滚动: ~50 秒
- 30 次滚动: ~2.5 分钟
- 100 次滚动: ~8 分钟

### 步骤 2：设置定期抓取

```bash
# 方法 1：使用 crontab（推荐）
crontab -e

# 添加以下行（每小时执行）
0 * * * * cd /Volumes/T7/Code/JobPal/JobPal-backend && /Users/stev/PyCharmMiscProject/.venv/bin/python scrape_eleduck.py >> /var/log/eleduck.log 2>&1

# 方法 2：手动运行
python scrape_eleduck.py
```

## 📊 数据量估算

| 滚动次数 | 预计帖子数 | 预计招聘数 | 时间 |
|---------|-----------|-----------|------|
| 10 | ~300 | ~120 | 50秒 |
| 30 | ~900 | ~360 | 2.5分钟 |
| 50 | ~1,500 | ~600 | 4分钟 |
| 100 | ~3,000 | ~1,200 | 8分钟 |

**说明**:
- 每次滚动约加载 30 条帖子
- 约 40% 是招聘相关帖子
- 电鸭每天约 50-100 个新帖子

## 💻 代码使用

### 使用 Feed API（日常）

```python
from app.services.scraper.sources.eleduck import EleduckScraper

scraper = EleduckScraper()
jobs = await scraper.fetch_job_list()  # 最新 25 条
await scraper.close()

print(f"找到 {len(jobs)} 个职位")
```

### 使用 Playwright（历史数据）

```python
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

scraper = EleduckPlaywrightScraper(headless=True)
jobs = await scraper.fetch_job_list(page=30)  # 30 次滚动
await scraper.close()

print(f"找到 {len(jobs)} 个职位")
```

## 🔧 配置说明

### Crontab 配置示例

```bash
# 每小时抓取
0 * * * * /path/to/scrape_eleduck.py

# 每 2 小时抓取
0 */2 * * * /path/to/scrape_eleduck.py

# 每天凌晨 2 点抓取
0 2 * * * /path/to/scrape_eleduck.py
```

### 日志查看

```bash
# 查看最新日志
tail -f /var/log/eleduck.log

# 查看今天的抓取记录
grep "$(date +%Y-%m-%d)" /var/log/eleduck.log
```

## 📈 数据积累时间线

假设每小时抓取一次：

| 时间 | 累计帖子数 | 累计招聘数 |
|------|-----------|-----------|
| 1 天 | ~1,200 | ~480 |
| 1 周 | ~8,400 | ~3,360 |
| 1 个月 | ~36,000 | ~14,400 |
| 3 个月 | ~108,000 | ~43,200 |

## ⚠️ 注意事项

### Playwright 使用注意

1. **首次使用**: 确保已安装 Chromium
   ```bash
   playwright install chromium
   ```

2. **速率限制**: 不要过于频繁抓取
   - 建议间隔 3-5 秒
   - 避免同时运行多个实例

3. **错误处理**: 如果浏览器崩溃
   ```bash
   # 清理缓存
   rm -rf /tmp/playwright*
   
   # 重新安装
   playwright install chromium
   ```

### Feed API 使用注意

1. **数据去重**: 通过 `source_id` 避免重复
2. **定期运行**: 建议每小时运行一次
3. **监控日志**: 定期检查是否正常运行

## 🎯 推荐策略

### 首次部署

```bash
# 1. 获取历史数据（3 个月）
python scrape_eleduck_history.py --scrolls 100

# 2. 设置定时任务
crontab -e
# 添加: 0 * * * * /path/to/scrape_eleduck.py
```

### 日常维护

```bash
# 每小时自动运行（crontab）
# 无需手动操作

# 定期检查日志
tail -f /var/log/eleduck.log
```

### 数据补充

```bash
# 如果发现数据缺失，补充抓取
python scrape_eleduck_history.py --scrolls 50
```

## 📊 监控和统计

### 查看数据库统计

```python
from app.database import SessionLocal
from app.models.job_listing import JobListing
from datetime import datetime, timedelta

db = SessionLocal()

# 总数
total = db.query(JobListing).filter_by(source='eleduck').count()
print(f"总职位数: {total}")

# 最近 7 天
week_ago = datetime.now() - timedelta(days=7)
recent = db.query(JobListing).filter(
    JobListing.source == 'eleduck',
    JobListing.pub_date >= week_ago
).count()
print(f"最近 7 天: {recent}")

db.close()
```

## ✅ 验证

### 测试 Feed API

```bash
python -c "
import asyncio
from app.services.scraper.sources.eleduck import EleduckScraper

async def test():
    scraper = EleduckScraper()
    jobs = await scraper.fetch_job_list()
    print(f'✅ Feed API: {len(jobs)} 个职位')
    await scraper.close()

asyncio.run(test())
"
```

### 测试 Playwright

```bash
python scrape_eleduck_history.py --scrolls 2 --no-save
```

## 🎉 总结

**获取历史数据**: 使用 Playwright 滚动加载（一次性）  
**日常维护**: 使用 Feed API 定期抓取（每小时）  
**数据完整性**: 通过 source_id 去重，确保不重复  

**预计效果**:
- 首次运行后: 获得 3 个月历史数据
- 持续运行后: 保持 100% 数据覆盖
- 维护成本: 极低（自动化）
