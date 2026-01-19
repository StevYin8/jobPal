# 爬虫定时任务问题诊断与修复

## 问题描述

从日志分析，发现两个严重问题：

### 1. 15号以后没有凌晨定时任务日志
- **现象**: 1月15日之后，凌晨1点的定时爬虫任务没有运行
- **可能原因**:
  - 应用重启后 scheduler 没有正确启动
  - Supervisor 配置问题导致应用崩溃
  - 环境变量 `SCRAPER_SCHEDULER_ENABLED` 被设置为 False

### 2. 所有HTTP请求都失败
- **现象**: 2026-01-19 01:00 的爬虫运行中，所有20个页面的HTTP请求都失败
- **日志**: `HTTP error on page X:` 后面没有具体错误信息
- **可能原因**:
  - SSL/TLS 证书验证问题
  - 网络连接超时
  - V2EX 服务器临时不可用
  - 服务器防火墙或网络配置问题
  - httpx 库的异常没有正确捕获和记录

## 诊断步骤

### 1. 运行诊断脚本

```bash
# 在服务器上运行
cd /var/www/jobpal-backend
chmod +x diagnose_scraper_issue.sh
./diagnose_scraper_issue.sh
```

这个脚本会检查：
- 应用运行状态
- 最近的日志
- Scheduler 启动日志
- 网络连接
- 环境变量配置

### 2. 测试网络连接

```bash
# 在服务器上运行
cd /var/www/jobpal-backend
source venv/bin/activate
python test_v2ex_connection.py
```

这个脚本会测试不同的连接配置，找出哪种方式可以成功连接 V2EX。

### 3. 检查应用日志

```bash
# 查看最近的日志
tail -100 /var/log/jobpal/jobpal.log

# 搜索 scheduler 相关日志
grep -i "scheduler" /var/log/jobpal/jobpal.log | tail -20

# 搜索错误日志
grep -i "error\|exception" /var/log/jobpal/jobpal.log | tail -30

# 查看 supervisor 日志
tail -50 /var/log/supervisor/jobpal-stderr.log
```

## 已实施的修复

### 1. 改进错误日志 (v2ex.py)

**问题**: 原来的错误日志没有输出完整的异常信息
```python
logger.error(f"HTTP error on page {page}: {type(e).__name__} - {str(e)}")
```

**修复**: 添加更详细的错误信息和堆栈跟踪
```python
error_msg = f"HTTP error on page {page}: {type(e).__name__}"
if hasattr(e, 'response') and e.response is not None:
    error_msg += f" (status={e.response.status_code})"
if str(e):
    error_msg += f" - {str(e)}"
logger.error(error_msg, exc_info=True)  # 添加完整堆栈跟踪
```

### 2. 创建诊断工具

- `diagnose_scraper_issue.sh`: 全面检查系统状态
- `test_v2ex_connection.py`: 测试不同的网络连接配置
- `fix_scraper_issues.sh`: 自动化修复脚本

## 部署修复

### 方式1: 使用自动化脚本

```bash
cd JobPal-backend
chmod +x fix_scraper_issues.sh
./fix_scraper_issues.sh
```

### 方式2: 手动部署

```bash
# 1. 上传修复后的文件
scp app/services/scraper/sources/v2ex.py root@47.76.137.150:/var/www/jobpal-backend/app/services/scraper/sources/
scp test_v2ex_connection.py root@47.76.137.150:/var/www/jobpal-backend/
scp diagnose_scraper_issue.sh root@47.76.137.150:/var/www/jobpal-backend/

# 2. 重启应用
ssh root@47.76.137.150 "supervisorctl restart jobpal"

# 3. 检查日志
ssh root@47.76.137.150 "tail -50 /var/log/jobpal/jobpal.log"
```

## 验证修复

### 1. 检查 Scheduler 是否启动

```bash
ssh root@47.76.137.150 "grep 'Scraper scheduler started' /var/log/jobpal/jobpal.log | tail -5"
```

应该看到类似：
```
2026-01-19 XX:XX:XX | INFO | Scraper scheduler started - will run daily at 01:00
```

### 2. 手动触发爬虫测试

```bash
# 方式1: 通过 API
curl -X POST http://47.76.137.150:8000/api/admin/scrape/trigger

# 方式2: 在服务器上直接运行
ssh root@47.76.137.150 "cd /var/www/jobpal-backend && source venv/bin/activate && python -c 'import asyncio; from app.services.scraper.sources.v2ex import V2EXScraper; asyncio.run(V2EXScraper().fetch_job_list(page=1))'"
```

### 3. 等待明天凌晨1点

查看定时任务是否正常运行：
```bash
# 第二天早上检查
ssh root@47.76.137.150 "grep '2026-01-20 01:' /var/log/jobpal/jobpal.log"
```

## 可能的根本原因

### 原因1: 应用重启导致 Scheduler 未启动

**检查**:
```bash
grep "Scraper scheduler started" /var/log/jobpal/jobpal.log | tail -5
```

**修复**: 确保 `.env` 文件中配置正确
```bash
SCRAPER_SCHEDULER_ENABLED=true
SCRAPER_SCHEDULE_HOUR=1
SCRAPER_SCHEDULE_MINUTE=0
```

### 原因2: 网络连接问题

**检查**: 运行 `test_v2ex_connection.py`

**可能的解决方案**:
1. 增加超时时间（已在代码中设置为30秒）
2. 添加重试机制（已实现）
3. 使用代理（如果需要）
4. 检查服务器防火墙规则

### 原因3: V2EX 反爬机制

**现象**: 短时间内大量请求被拒绝

**解决方案**:
- 已增加请求间隔（列表页3秒，详情页2秒）
- 添加更真实的 User-Agent
- 禁用 SSL 验证（避免 LibreSSL 兼容性问题）

### 原因4: SSL/TLS 证书问题

**检查**:
```bash
curl -v https://www.v2ex.com/go/jobs
```

**解决方案**: 已在代码中设置 `verify=False`

## 监控建议

### 1. 设置日志告警

在服务器上添加监控脚本，当爬虫失败时发送通知：

```bash
# /var/www/jobpal-backend/scripts/monitor_scraper.sh
#!/bin/bash
LOG_FILE="/var/log/jobpal/jobpal.log"
LAST_CHECK="/tmp/scraper_last_check"

# 检查今天凌晨1点后是否有成功的爬虫日志
TODAY=$(date +%Y-%m-%d)
if grep "$TODAY 01:" "$LOG_FILE" | grep -q "Daily scrape completed"; then
    echo "✅ Scraper ran successfully today"
else
    echo "❌ Scraper did not run today or failed"
    # 这里可以添加发送通知的逻辑
fi
```

### 2. 添加健康检查端点

在 `app/api/routes/admin.py` 中添加：

```python
@router.get("/scrape/health")
async def scraper_health():
    """检查爬虫健康状态"""
    from app.services.scheduler import get_scheduler
    scheduler = get_scheduler()
    status = scheduler.get_status()
    return {
        "healthy": status["is_running"],
        "status": status
    }
```

## 下一步行动

1. ✅ 改进错误日志（已完成）
2. ⏳ 运行诊断脚本，确定具体原因
3. ⏳ 部署修复
4. ⏳ 验证 Scheduler 正常启动
5. ⏳ 等待明天凌晨1点验证定时任务
6. ⏳ 根据诊断结果进一步优化

## 联系方式

如果问题持续，请提供以下信息：
1. `diagnose_scraper_issue.sh` 的完整输出
2. `test_v2ex_connection.py` 的测试结果
3. 最近的应用日志（最后100行）
4. Supervisor 错误日志
