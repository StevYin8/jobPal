#!/bin/bash
# 诊断爬虫定时任务问题

echo "=========================================="
echo "JobPal 爬虫定时任务诊断"
echo "=========================================="
echo ""

# 1. 检查应用是否运行
echo "1️⃣ 检查应用状态..."
echo "---"
supervisorctl status jobpal
echo ""

# 2. 检查最近的应用日志
echo "2️⃣ 最近的应用日志 (最后50行)..."
echo "---"
tail -50 /var/log/jobpal/jobpal.log 2>/dev/null || echo "❌ 日志文件不存在"
echo ""

# 3. 检查定时任务相关日志
echo "3️⃣ 搜索定时任务相关日志..."
echo "---"
echo "最近的 scheduler 日志:"
grep -i "scheduler\|daily scrape\|scheduled" /var/log/jobpal/jobpal.log 2>/dev/null | tail -20 || echo "❌ 未找到相关日志"
echo ""

# 4. 检查1月15日之后的日志
echo "4️⃣ 检查1月15日之后的日志..."
echo "---"
grep "2026-01-1[5-9]\|2026-01-2" /var/log/jobpal/jobpal.log 2>/dev/null | head -20 || echo "❌ 未找到15号之后的日志"
echo ""

# 5. 检查网络连接
echo "5️⃣ 测试网络连接..."
echo "---"
echo "测试 V2EX 连接:"
curl -I -s --connect-timeout 5 https://www.v2ex.com/go/jobs | head -5 || echo "❌ 无法连接到 V2EX"
echo ""

# 6. 检查环境变量
echo "6️⃣ 检查环境变量配置..."
echo "---"
if [ -f /var/www/jobpal-backend/.env ]; then
    echo "SCRAPER_SCHEDULER_ENABLED=$(grep SCRAPER_SCHEDULER_ENABLED /var/www/jobpal-backend/.env)"
    echo "SCRAPER_SCHEDULE_HOUR=$(grep SCRAPER_SCHEDULE_HOUR /var/www/jobpal-backend/.env)"
    echo "SCRAPER_SCHEDULE_MINUTE=$(grep SCRAPER_SCHEDULE_MINUTE /var/www/jobpal-backend/.env)"
else
    echo "❌ .env 文件不存在"
fi
echo ""

# 7. 检查进程
echo "7️⃣ 检查 Python 进程..."
echo "---"
ps aux | grep "python.*main.py" | grep -v grep || echo "❌ 未找到运行中的进程"
echo ""

# 8. 检查最近的错误
echo "8️⃣ 最近的错误日志..."
echo "---"
grep -i "error\|exception\|failed" /var/log/jobpal/jobpal.log 2>/dev/null | tail -20 || echo "✅ 未找到错误"
echo ""

# 9. 检查 supervisor 日志
echo "9️⃣ Supervisor 错误日志..."
echo "---"
tail -20 /var/log/supervisor/jobpal-stderr.log 2>/dev/null || echo "❌ Supervisor 错误日志不存在"
echo ""

echo "=========================================="
echo "诊断完成"
echo "=========================================="
