# 爬虫诊断和修复工具

## 问题概述

**症状**:
1. 1月15日之后，凌晨定时爬虫任务没有日志
2. 2026-01-19 01:00 的爬虫运行中，所有20个页面的HTTP请求都失败

**可能原因**:
- Scheduler 未正确启动
- 网络连接问题（SSL、超时、防火墙）
- V2EX 反爬机制
- 应用配置问题

## 工具列表

### 1. 诊断工具

#### `diagnose_scraper_issue.sh` - 全面系统诊断
**用途**: 检查应用状态、日志、网络连接、环境变量等

**使用方法**:
```bash
# 本地运行（会SSH到服务器）
cd JobPal-backend
chmod +x diagnose_scraper_issue.sh
./diagnose_scraper_issue.sh

# 或在服务器上直接运行
ssh root@47.76.137.150
cd /var/www/jobpal-backend
./diagnose_scraper_issue.sh
```

**检查项目**:
- ✅ 应用运行状态
- ✅ 最近50行日志
- ✅ Scheduler 相关日志
- ✅ 1月15日后的日志
- ✅ V2EX 网络连接
- ✅ 环境变量配置
- ✅ Python 进程
- ✅ 错误日志
- ✅ Supervisor 日志

---

#### `test_v2ex_connection.py` - 网络连接测试
**用途**: 测试不同配置下的 V2EX 连接

**使用方法**:
```bash
# 在服务器上运行
ssh root@47.76.137.150
cd /var/www/jobpal-backend
source venv/bin/activate
python test_v2ex_connection.py
```

**测试项目**:
1. 基本连接（禁用SSL验证）
2. 启用SSL验证
3. 更长的超时时间（60秒）
4. 强制使用 HTTP/1.1
5. 最简单配置
6. 使用 requests 库（对比）

---

#### `check_scraper_status.sh` - 快速状态检查
**用途**: 日常快速检查爬虫运行状态

**使用方法**:
```bash
cd JobPal-backend
chmod +x check_scraper_status.sh
./check_scraper_status.sh
```

**检查项目**:
- ✅ 应用状态
- ✅ Scheduler 状态
- ✅ 今天的爬虫运行记录
- ✅ 最近的错误
- ✅ 下次运行时间
- ✅ 最近的日志

---

### 2. 修复工具

#### `fix_scraper_issues.sh` - 自动化修复脚本
**用途**: 一键部署修复并验证

**使用方法**:
```bash
cd JobPal-backend
chmod +x fix_scraper_issues.sh
./fix_scraper_issues.sh
```

**执行步骤**:
1. 运行诊断脚本
2. 上传修复后的 v2ex.py
3. 上传网络测试脚本
4. 重启应用
5. 运行网络测试
6. 验证 Scheduler 启动

**输出文件**:
- `diagnosis_output.txt` - 诊断结果
- 服务器上的 `network_test_output.txt` - 网络测试结果

---

### 3. 文档

#### `SCRAPER_ISSUE_DIAGNOSIS.md` - 详细诊断文档
**内容**:
- 问题描述和分析
- 详细诊断步骤
- 已实施的修复
- 部署方法
- 验证步骤
- 可能的根本原因
- 监控建议

---

## 使用流程

### 场景1: 发现爬虫没有运行

```bash
# 1. 快速检查状态
./check_scraper_status.sh

# 2. 如果发现问题，运行完整诊断
./diagnose_scraper_issue.sh > diagnosis.log

# 3. 查看诊断结果
cat diagnosis.log

# 4. 如果需要修复，运行修复脚本
./fix_scraper_issues.sh
```

### 场景2: 爬虫运行但所有请求失败

```bash
# 1. 测试网络连接
ssh root@47.76.137.150 "cd /var/www/jobpal-backend && source venv/bin/activate && python test_v2ex_connection.py"

# 2. 根据测试结果调整配置
# 如果所有测试都失败，可能是服务器网络问题
# 如果部分测试成功，调整 v2ex.py 中的连接配置

# 3. 部署修复
./fix_scraper_issues.sh
```

### 场景3: 定期监控

```bash
# 每天早上检查昨晚的爬虫运行情况
./check_scraper_status.sh

# 或设置 cron 任务自动检查
# 在服务器上添加:
# 0 2 * * * /var/www/jobpal-backend/check_scraper_status.sh >> /var/log/jobpal/scraper_check.log 2>&1
```

---

## 手动操作

### 查看日志

```bash
# 实时查看日志
ssh root@47.76.137.150 "tail -f /var/log/jobpal/jobpal.log"

# 查看今天的爬虫日志
ssh root@47.76.137.150 "grep '$(date +%Y-%m-%d) 01:' /var/log/jobpal/jobpal.log"

# 搜索错误
ssh root@47.76.137.150 "grep -i 'error\|exception' /var/log/jobpal/jobpal.log | tail -20"
```

### 手动触发爬虫

```bash
# 方式1: 通过 API
curl -X POST http://47.76.137.150:8000/api/admin/scrape/trigger

# 方式2: 在服务器上运行 Python 脚本
ssh root@47.76.137.150 << 'EOF'
cd /var/www/jobpal-backend
source venv/bin/activate
python << 'PYTHON'
import asyncio
from app.services.scraper.sources.v2ex import V2EXScraper

async def test():
    scraper = V2EXScraper()
    jobs = await scraper.fetch_job_list(page=1)
    print(f"Found {len(jobs)} jobs")
    await scraper.close()

asyncio.run(test())
PYTHON
EOF
```

### 重启应用

```bash
# 重启
ssh root@47.76.137.150 "supervisorctl restart jobpal"

# 检查状态
ssh root@47.76.137.150 "supervisorctl status jobpal"

# 查看启动日志
ssh root@47.76.137.150 "tail -50 /var/log/jobpal/jobpal.log"
```

### 检查环境变量

```bash
ssh root@47.76.137.150 "cat /var/www/jobpal-backend/.env | grep SCRAPER"
```

应该看到:
```
SCRAPER_SCHEDULER_ENABLED=true
SCRAPER_SCHEDULE_HOUR=1
SCRAPER_SCHEDULE_MINUTE=0
SCRAPER_MAX_PAGES=20
SCRAPER_FETCH_DETAILS=true
```

---

## 已实施的修复

### 1. 改进错误日志 (v2ex.py)

**修改位置**: `app/services/scraper/sources/v2ex.py` 第1227行

**改进内容**:
- 添加 HTTP 状态码
- 添加完整的异常信息
- 添加堆栈跟踪 (`exc_info=True`)

**效果**: 现在可以看到完整的错误信息，而不是空白的 "HTTP error on page X:"

### 2. 创建诊断工具集

- ✅ 全面系统诊断脚本
- ✅ 网络连接测试脚本
- ✅ 快速状态检查脚本
- ✅ 自动化修复脚本
- ✅ 详细文档

---

## 常见问题

### Q1: Scheduler 没有启动怎么办？

**检查**:
```bash
ssh root@47.76.137.150 "grep 'Scraper scheduler started' /var/log/jobpal/jobpal.log | tail -1"
```

**解决**:
1. 检查环境变量: `SCRAPER_SCHEDULER_ENABLED=true`
2. 重启应用: `supervisorctl restart jobpal`
3. 查看启动日志确认

### Q2: 所有HTTP请求都失败怎么办？

**诊断**:
```bash
# 运行网络测试
ssh root@47.76.137.150 "cd /var/www/jobpal-backend && source venv/bin/activate && python test_v2ex_connection.py"
```

**可能原因**:
- 服务器网络问题
- V2EX 临时不可用
- 防火墙阻止
- SSL 证书问题

**解决**:
1. 检查服务器网络: `ping www.v2ex.com`
2. 检查防火墙规则
3. 尝试使用代理
4. 联系服务器提供商

### Q3: 如何验证修复是否成功？

**立即验证**:
```bash
# 手动触发爬虫
curl -X POST http://47.76.137.150:8000/api/admin/scrape/trigger

# 查看日志
ssh root@47.76.137.150 "tail -100 /var/log/jobpal/jobpal.log"
```

**第二天验证**:
```bash
# 检查昨晚的定时任务
./check_scraper_status.sh
```

---

## 联系支持

如果问题持续，请提供:
1. `diagnose_scraper_issue.sh` 的完整输出
2. `test_v2ex_connection.py` 的测试结果
3. 最近100行应用日志
4. Supervisor 错误日志

保存诊断信息:
```bash
./diagnose_scraper_issue.sh > diagnosis_$(date +%Y%m%d_%H%M%S).log
ssh root@47.76.137.150 "cd /var/www/jobpal-backend && source venv/bin/activate && python test_v2ex_connection.py" > network_test_$(date +%Y%m%d_%H%M%S).log
```
