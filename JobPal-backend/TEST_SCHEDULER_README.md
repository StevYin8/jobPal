# 定时任务测试指南

## 快速开始

### 本地测试

```bash
# 方式1: 使用脚本（最简单）
cd JobPal-backend
./test_scheduler_now.sh

# 方式2: 使用 Python 命令
python -m tests.test_scraper 17
# 或
python -m tests.test_scraper scheduler
```

### 服务器测试

```bash
# 在服务器上运行
ssh root@47.76.137.150 "cd /var/www/jobpal-backend && source venv/bin/activate && python -m tests.test_scraper 17"
```

## 测试内容

这个测试会执行完整的定时任务流程：

1. ✅ 读取配置（从 `.env` 文件）
2. ✅ 创建 Scheduler 实例
3. ✅ 调用 `run_now()` 立即执行任务
4. ✅ 爬取 V2EX 职位（最多20页）
5. ✅ 获取详情页和完整JD
6. ✅ 使用 LLM 解析缺失信息
7. ✅ 保存到数据库
8. ✅ 显示统计结果

## 配置说明

测试使用的配置来自 `.env` 文件：

```bash
# 定时任务配置
SCRAPER_SCHEDULER_ENABLED=true
SCRAPER_SCHEDULE_HOUR=1          # 每天凌晨1点
SCRAPER_SCHEDULE_MINUTE=0
SCRAPER_MAX_PAGES=20             # 最多爬取20页
SCRAPER_FETCH_DETAILS=true       # 获取详情页
```

## 输出示例

```
==========================================================
测试定时任务立即运行
==========================================================
配置:
  - 最大页数: 20
  - 获取详情: True
  - 天数限制: 30天
  - 代理: 无

开始运行定时任务...
------------------------------------------------------------
==========================================================
Starting scheduled daily job scrape...
Time: 2026-01-19 15:30:00
==========================================================
Found 290 existing jobs in database
Starting full scrape: max_pages=20, days_limit=30, save_to_db=True
Fetching V2EX page 1/20
Found 25 items with selector 'div.cell[class*="t_"]'
  Fetching: [公司名] 招聘 Python 后端工程师...
  Fetching: [北京] 全栈工程师 15-25k...
...
==========================================================
Daily scrape completed!
Total jobs found and saved: 45
==========================================================

==========================================================
定时任务运行完成!
==========================================================

结果:
v2ex:
  total_found: 45
  saved: 45
```

## 与其他测试的区别

### `test_scheduler_run()` (新增)
- ✅ 完全模拟定时任务
- ✅ 使用真实配置
- ✅ 保存到数据库
- ✅ 显示完整统计
- 🎯 **用于测试定时任务是否正常工作**

### `test_full_scrape_to_db()` (已有)
- ✅ 完整爬取流程
- ✅ 保存到数据库
- ⚠️ 使用硬编码参数
- 🎯 **用于测试爬虫功能**

### `test_full_scrape_preview()` (已有)
- ✅ 完整爬取流程
- ❌ 不保存到数据库
- ⚠️ 只预览前5条
- 🎯 **用于快速预览**

## 常见问题

### Q: 测试会影响定时调度吗？

**A**: 不会。测试只是调用 `run_now()` 方法，不会启动或停止 scheduler。定时任务仍然会在凌晨1点正常运行。

### Q: 测试会重复保存数据吗？

**A**: 不会。爬虫有去重机制：
- 数据库查重（通过 `source_id`）
- 标题去重
- 内容指纹去重

### Q: 测试需要多长时间？

**A**: 取决于配置：
- 20页 × 25条/页 = 最多500条
- 每条详情页需要2秒
- 预计：20-30分钟

### Q: 如何只测试几页？

**A**: 修改 `.env` 文件：
```bash
SCRAPER_MAX_PAGES=2  # 只爬2页
```

或者使用 `test_full_scrape_preview()`：
```bash
python -m tests.test_scraper 7
```

## 调试技巧

### 查看详细日志

测试会输出详细的日志，包括：
- 每页的爬取进度
- 每个职位的处理状态
- LLM 调用情况
- 数据库保存结果

### 如果测试失败

1. 检查网络连接：
   ```bash
   python test_v2ex_connection.py
   ```

2. 检查数据库连接：
   ```bash
   python -m tests.test_scraper 4
   ```

3. 查看错误堆栈：
   测试会自动打印完整的错误信息

## 所有测试命令

```bash
# 定时任务测试
python -m tests.test_scraper 17    # 或 scheduler

# 其他测试
python -m tests.test_scraper 1     # 爬取列表（不入库）
python -m tests.test_scraper 2     # 爬取详情
python -m tests.test_scraper 3     # 保存到数据库
python -m tests.test_scraper 4     # 查询数据库
python -m tests.test_scraper 7     # 完整爬取预览（不入库）
python -m tests.test_scraper 8     # 完整爬取并保存
python -m tests.test_scraper 16    # 综合测试
```

## 相关文档

- `QUICK_FIX_GUIDE.md` - 快速修复指南
- `SCRAPER_TOOLS_README.md` - 所有工具说明
- `SCRAPER_ISSUE_DIAGNOSIS.md` - 问题诊断
