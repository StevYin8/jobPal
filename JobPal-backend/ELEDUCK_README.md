# 电鸭爬虫 - 快速开始

## 🚀 一键设置

```bash
./setup_eleduck.sh
```

选择选项 2（正式运行），等待 8-10 分钟即可完成初始化。

## 📋 手动设置

### 步骤 1：测试（可选）

```bash
python scripts/scrape_eleduck_init.py --test --scrolls 5
```

### 步骤 2：正式运行

```bash
python scripts/scrape_eleduck_init.py --save --scrolls 100
```

### 步骤 3：启动服务

```bash
uvicorn app.main:app --reload
```

## ✅ 验证

```bash
# 查看定时任务状态
curl http://localhost:8000/api/jobs/scheduler/status

# 查看数据库
python -c "
from app.database import SessionLocal
from app.models.job_listing import JobListing
db = SessionLocal()
count = db.query(JobListing).filter_by(source='eleduck').count()
print(f'电鸭职位数: {count}')
db.close()
"
```

## 📊 预期结果

- **初始化**: ~1,200 个招聘职位（3 个月）
- **每天新增**: 2-5 个招聘职位
- **运行时间**: 每天凌晨 1 点自动运行

## 📖 详细文档

- [完整解决方案](ELEDUCK_COMPLETE_SOLUTION.md)
- [设置指南](ELEDUCK_SETUP_GUIDE.md)
- [历史数据策略](ELEDUCK_HISTORICAL_DATA_STRATEGY.md)

## 🎯 工作原理

1. **首次运行**: Playwright 滚动加载 → 获取 3 个月历史数据
2. **日常运行**: Feed API → 每天凌晨 1 点自动抓取增量
3. **数据去重**: source_id → 自动跳过已存在的职位

## ⚠️ 注意事项

- Chromium 已安装（之前步骤）
- 首次运行需要 8-10 分钟
- 定时任务自动启动，无需手动配置

## 🎉 完成

设置完成后，系统将自动维护电鸭数据，无需任何手动操作！
