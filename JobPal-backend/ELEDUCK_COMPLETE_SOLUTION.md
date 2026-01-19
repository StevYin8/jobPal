# 电鸭爬虫完整解决方案

## 🎯 需求

1. **首次运行**: 一次性获取 3 个月历史数据
2. **日常运行**: 每天凌晨 1 点自动抓取增量数据（和 V2EX 一起）

## ✅ 解决方案

### 架构设计

```
┌─────────────────────────────────────────────────────────┐
│                    电鸭数据获取                          │
└─────────────────────────────────────────────────────────┘
                           │
        ┌──────────────────┴──────────────────┐
        │                                     │
   首次初始化                            日常增量
        │                                     │
        ▼                                     ▼
┌───────────────────┐              ┌──────────────────┐
│ Playwright 滚动   │              │   Feed API       │
│ - 获取历史数据    │              │ - 最新 25 条     │
│ - 100 次滚动      │              │ - 每天凌晨 1 点  │
│ - ~3000 条帖子    │              │ - 自动去重       │
│ - ~1200 个招聘    │              │ - 2-5 个新职位   │
└───────────────────┘              └──────────────────┘
        │                                     │
        └──────────────────┬──────────────────┘
                           ▼
                    ┌─────────────┐
                    │   数据库     │
                    │  (去重保存)  │
                    └─────────────┘
```

### 技术实现

1. **首次初始化**: `scripts/scrape_eleduck_init.py`
   - 使用 Playwright 滚动加载
   - 获取 3 个月历史数据
   - 一次性运行

2. **日常增量**: `app/services/scheduler.py`
   - 使用 Feed API
   - 每天凌晨 1 点自动运行
   - 和 V2EX 一起抓取

3. **数据去重**: 通过 `source_id` 确保不重复

## 🚀 使用步骤

### 步骤 1：首次初始化（必须）

```bash
# 测试运行（查看效果，不保存）
python scripts/scrape_eleduck_init.py --test --scrolls 5

# 正式运行（保存到数据库）
python scripts/scrape_eleduck_init.py --save --scrolls 100
```

**预计时间**: 8-10 分钟  
**预计结果**: ~1200 个招聘职位（3 个月）

### 步骤 2：启动后端服务

```bash
# 启动服务（定时任务自动启动）
uvicorn app.main:app --reload
```

### 步骤 3：验证定时任务

```bash
# 查看定时任务状态
curl http://localhost:8000/api/jobs/scheduler/status
```

### 步骤 4：完成！

系统将在每天凌晨 1 点自动运行，无需手动操作。

## 📊 数据流程

### 首次运行

```
用户执行初始化脚本
    ↓
启动 Playwright 浏览器
    ↓
访问电鸭招聘分类页面
    ↓
滚动加载 100 次（每次 ~30 条）
    ↓
提取所有帖子数据
    ↓
过滤招聘相关帖子
    ↓
检查数据库去重
    ↓
保存新职位到数据库
    ↓
完成（~1200 个招聘）
```

### 日常运行（每天凌晨 1 点）

```
定时任务触发
    ↓
┌─────────────────┬─────────────────┐
│   V2EX 爬虫     │   电鸭爬虫      │
│  (20 页详情)    │  (Feed API)     │
└─────────────────┴─────────────────┘
    ↓                    ↓
获取最新帖子        获取最新 25 条
    ↓                    ↓
解析职位信息        解析职位信息
    ↓                    ↓
    └────────┬───────────┘
             ↓
      检查数据库去重
             ↓
      保存新职位
             ↓
      记录日志
             ↓
          完成
```

## 📁 文件清单

### 核心文件

- ✅ `app/services/scraper/sources/eleduck.py` - Feed API 爬虫
- ✅ `app/services/scraper/sources/eleduck_playwright.py` - Playwright 爬虫
- ✅ `app/services/scheduler.py` - 定时任务（已更新支持电鸭）
- ✅ `scripts/scrape_eleduck_init.py` - 初始化脚本

### 文档文件

- ✅ `ELEDUCK_SETUP_GUIDE.md` - 设置指南
- ✅ `ELEDUCK_COMPLETE_SOLUTION.md` - 本文档
- ✅ `ELEDUCK_FIXED.md` - Feed API 发现过程

## 🔧 配置说明

### 定时任务配置

在 `.env` 文件中：

```bash
# 定时任务配置
SCRAPER_SCHEDULER_ENABLED=true
SCRAPER_SCHEDULE_HOUR=1      # 凌晨 1 点
SCRAPER_SCHEDULE_MINUTE=0
SCRAPER_MAX_PAGES=20         # V2EX 最大页数
```

### 初始化配置

```bash
# 默认配置（推荐）
python scripts/scrape_eleduck_init.py --save --scrolls 100

# 自定义配置
python scripts/scrape_eleduck_init.py --save --scrolls 150  # 更多历史数据
python scripts/scrape_eleduck_init.py --save --scrolls 50   # 更少历史数据
```

## 📊 数据量预估

### 首次初始化

| 滚动次数 | 帖子数 | 招聘数 | 时间 | 覆盖期 |
|---------|-------|-------|------|--------|
| 50 | ~1,500 | ~600 | 4分钟 | 2个月 |
| 100 | ~3,000 | ~1,200 | 8分钟 | 3个月 |
| 150 | ~4,500 | ~1,800 | 12分钟 | 4个月 |

### 日常增量

- **频率**: 每天凌晨 1 点
- **来源**: Feed API（最新 25 条）
- **新增**: 2-5 个招聘/天
- **去重**: 自动跳过已存在

### 长期积累

| 时间 | V2EX | 电鸭 | 总计 |
|------|------|------|------|
| 初始化后 | ~500 | ~1,200 | ~1,700 |
| 1 周后 | ~550 | ~1,230 | ~1,780 |
| 1 个月后 | ~700 | ~1,350 | ~2,050 |
| 3 个月后 | ~1,200 | ~1,650 | ~2,850 |

## ✅ 验证清单

### 初始化验证

```bash
# 1. 测试 Playwright
python scripts/scrape_eleduck_init.py --test --scrolls 2

# 2. 正式运行
python scripts/scrape_eleduck_init.py --save --scrolls 100

# 3. 检查数据库
python -c "
from app.database import SessionLocal
from app.models.job_listing import JobListing

db = SessionLocal()
count = db.query(JobListing).filter_by(source='eleduck').count()
print(f'电鸭职位数: {count}')
db.close()
"
```

### 定时任务验证

```bash
# 1. 启动服务
uvicorn app.main:app --reload

# 2. 查看状态
curl http://localhost:8000/api/jobs/scheduler/status

# 3. 手动触发测试
curl -X POST http://localhost:8000/api/jobs/scheduler/run

# 4. 查看日志
tail -f logs/app.log | grep -E "eleduck|Eleduck"
```

## 🎯 最佳实践

### 首次部署

1. **测试环境先试**
   ```bash
   python scripts/scrape_eleduck_init.py --test --scrolls 5
   ```

2. **正式环境运行**
   ```bash
   python scripts/scrape_eleduck_init.py --save --scrolls 100
   ```

3. **验证数据**
   ```bash
   # 检查数据库
   # 查看日志
   # 测试 API
   ```

### 日常维护

1. **监控日志**
   ```bash
   tail -f logs/app.log | grep "Daily scrape"
   ```

2. **定期检查**
   ```bash
   # 每周检查一次定时任务状态
   curl http://localhost:8000/api/jobs/scheduler/status
   ```

3. **数据统计**
   ```python
   # 每月统计一次数据量
   # 确保数据持续增长
   ```

## ⚠️ 常见问题

### Q1: Playwright 启动失败

```bash
# 解决方案
playwright install chromium
rm -rf /tmp/playwright*
```

### Q2: 数据重复

不会重复！系统通过 `source_id` 自动去重。

### Q3: 定时任务没运行

```bash
# 检查配置
grep SCRAPER .env

# 检查日志
grep "scheduler" logs/app.log

# 手动触发测试
curl -X POST http://localhost:8000/api/jobs/scheduler/run
```

### Q4: 初始化太慢

```bash
# 减少滚动次数
python scripts/scrape_eleduck_init.py --save --scrolls 50

# 或分批运行
python scripts/scrape_eleduck_init.py --save --scrolls 30
# 等待完成后再运行
python scripts/scrape_eleduck_init.py --save --scrolls 30
```

## 🎉 总结

### 已实现功能

- ✅ 首次初始化：Playwright 滚动加载获取历史数据
- ✅ 日常增量：Feed API 每天自动抓取
- ✅ 自动去重：通过 source_id 避免重复
- ✅ 定时任务：每天凌晨 1 点自动运行
- ✅ 统一管理：和 V2EX 使用同一个 scheduler

### 使用流程

```bash
# 1. 首次初始化（一次性）
python scripts/scrape_eleduck_init.py --save --scrolls 100

# 2. 启动服务（定时任务自动启动）
uvicorn app.main:app --reload

# 3. 完成！系统自动维护
```

### 预期效果

- **初始化后**: ~1,200 个招聘职位
- **每天新增**: 2-5 个招聘职位
- **3 个月后**: ~1,650 个招聘职位
- **维护成本**: 零（全自动）

---

**方案完整，可以立即使用！** 🚀
