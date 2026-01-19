# 电鸭爬虫设置指南

## 🎯 目标

- 首次运行：获取 3 个月历史数据
- 日常运行：每天凌晨 1 点自动抓取增量数据（和 V2EX 一起）

## 🚀 快速开始

### 步骤 1：首次初始化（获取历史数据）

```bash
# 测试运行（不保存，查看效果）
python scripts/scrape_eleduck_init.py --test --scrolls 5

# 正式运行（保存到数据库，获取 3 个月数据）
python scripts/scrape_eleduck_init.py --save --scrolls 100
```

**参数说明**:
- `--scrolls 100`: 滚动 100 次，约 3000 条帖子，约 3 个月数据
- `--save`: 保存到数据库（必须）
- `--test`: 测试模式，不保存

**预计时间**: 约 8-10 分钟

### 步骤 2：验证定时任务

定时任务已自动配置，无需手动设置！

```bash
# 查看定时任务状态
curl http://localhost:8000/api/jobs/scheduler/status

# 或访问浏览器
open http://localhost:8000/api/jobs/scheduler/status
```

### 步骤 3：完成！

系统将在每天凌晨 1 点自动运行，同时抓取：
- ✅ V2EX 增量数据
- ✅ 电鸭增量数据（Feed API，最新 25 条）

## 📊 数据量说明

### 首次初始化

| 滚动次数 | 预计帖子数 | 预计招聘数 | 时间 | 覆盖时间 |
|---------|-----------|-----------|------|---------|
| 30 | ~900 | ~360 | 2.5分钟 | ~1个月 |
| 50 | ~1,500 | ~600 | 4分钟 | ~2个月 |
| 100 | ~3,000 | ~1,200 | 8分钟 | ~3个月 |
| 150 | ~4,500 | ~1,800 | 12分钟 | ~4个月 |

### 日常增量

每天凌晨 1 点自动运行：
- 电鸭 Feed API: 最新 25 条帖子
- 预计新增: 2-5 个招聘职位/天
- 去重: 自动跳过已存在的职位

## 🔧 配置说明

### 定时任务配置

定时任务在 `app/config.py` 中配置：

```python
# Scraper Scheduler Configuration
scraper_scheduler_enabled: bool = True  # 启用定时任务
scraper_schedule_hour: int = 1          # 运行时间：凌晨1点
scraper_schedule_minute: int = 0        # 分钟：0
```

### 修改运行时间

编辑 `.env` 文件：

```bash
# 改为凌晨 2 点运行
SCRAPER_SCHEDULE_HOUR=2
SCRAPER_SCHEDULE_MINUTE=0
```

## 📝 命令参考

### 初始化脚本

```bash
# 基本用法
python scripts/scrape_eleduck_init.py --save

# 自定义滚动次数
python scripts/scrape_eleduck_init.py --save --scrolls 50

# 测试模式（不保存）
python scripts/scrape_eleduck_init.py --test --scrolls 10

# 查看帮助
python scripts/scrape_eleduck_init.py --help
```

### 手动触发定时任务

```bash
# 方法 1：通过 API
curl -X POST http://localhost:8000/api/jobs/scheduler/run

# 方法 2：通过测试脚本
python -m tests.test_scraper 17
```

### 查看日志

```bash
# 查看应用日志
tail -f logs/app.log

# 查看定时任务日志
grep "Daily scrape" logs/app.log
```

## 🎯 工作流程

### 首次部署

```
1. 运行初始化脚本
   └─> 获取 3 个月历史数据（~1200 个招聘）
   
2. 启动后端服务
   └─> 定时任务自动启动
   
3. 等待凌晨 1 点
   └─> 自动抓取增量数据
```

### 日常运行

```
每天凌晨 1:00
├─> V2EX: 抓取最新帖子（20页）
└─> 电鸭: 抓取最新帖子（Feed API，25条）
    ├─> 去重检查
    ├─> 保存新职位
    └─> 记录日志
```

## ✅ 验证

### 检查数据库

```python
from app.database import SessionLocal
from app.models.job_listing import JobListing

db = SessionLocal()

# 查询电鸭职位总数
total = db.query(JobListing).filter_by(source='eleduck').count()
print(f"电鸭职位总数: {total}")

# 查询最近 7 天
from datetime import datetime, timedelta
week_ago = datetime.now() - timedelta(days=7)
recent = db.query(JobListing).filter(
    JobListing.source == 'eleduck',
    JobListing.created_at >= week_ago
).count()
print(f"最近 7 天: {recent}")

db.close()
```

### 检查定时任务

```bash
# 查看状态
curl http://localhost:8000/api/jobs/scheduler/status | python -m json.tool

# 预期输出
{
  "is_running": true,
  "schedule": "Daily at 01:00 (Asia/Shanghai)",
  "next_run": "2026-01-20T01:00:00+08:00",
  "last_run": {
    "status": "success",
    "timestamp": "2026-01-19T01:00:00",
    "results": {
      "v2ex": {"saved": 45},
      "eleduck": {"saved": 3}
    }
  }
}
```

## ⚠️ 注意事项

### Playwright 要求

1. **Chromium 已安装**: 在之前的步骤中已安装
2. **首次运行较慢**: 需要启动浏览器，正常现象
3. **内存占用**: 约 200-300MB，运行完成后释放

### 数据去重

- 通过 `source_id` 去重
- 已存在的职位会自动跳过
- 不会产生重复数据

### 错误处理

如果初始化失败：

```bash
# 1. 检查 Chromium
playwright install chromium

# 2. 清理缓存
rm -rf /tmp/playwright*

# 3. 重新运行
python scripts/scrape_eleduck_init.py --save --scrolls 100
```

## 📊 监控

### 查看抓取日志

```bash
# 实时查看
tail -f logs/app.log | grep -E "eleduck|Eleduck"

# 查看今天的抓取
grep "$(date +%Y-%m-%d)" logs/app.log | grep eleduck
```

### 数据统计

```python
# 按来源统计
from app.database import SessionLocal
from app.models.job_listing import JobListing
from sqlalchemy import func

db = SessionLocal()

stats = db.query(
    JobListing.source,
    func.count(JobListing.id).label('count')
).group_by(JobListing.source).all()

for source, count in stats:
    print(f"{source}: {count} 个职位")

db.close()
```

## 🎉 完成

设置完成后：

- ✅ 历史数据已导入（3 个月）
- ✅ 定时任务已配置（每天凌晨 1 点）
- ✅ 自动去重已启用
- ✅ 无需手动维护

系统将自动保持数据更新！
