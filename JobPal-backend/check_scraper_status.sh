#!/bin/bash
# 快速检查爬虫状态

SERVER="root@47.76.137.150"

echo "=========================================="
echo "爬虫状态快速检查"
echo "=========================================="
echo ""

ssh $SERVER << 'ENDSSH'

# 1. 检查应用状态
echo "1️⃣ 应用状态:"
supervisorctl status jobpal
echo ""

# 2. 检查 Scheduler 是否运行
echo "2️⃣ Scheduler 状态:"
if grep -q "Scraper scheduler started" /var/log/jobpal/jobpal.log; then
    echo "✅ Scheduler 已启动"
    echo "最后启动时间:"
    grep "Scraper scheduler started" /var/log/jobpal/jobpal.log | tail -1
else
    echo "❌ Scheduler 未启动"
fi
echo ""

# 3. 检查今天是否有爬虫运行
echo "3️⃣ 今天的爬虫运行记录:"
TODAY=$(date +%Y-%m-%d)
if grep -q "$TODAY 01:.*Starting scheduled daily job scrape" /var/log/jobpal/jobpal.log; then
    echo "✅ 今天凌晨1点爬虫已运行"
    grep "$TODAY 01:" /var/log/jobpal/jobpal.log | head -5
    echo "..."
    if grep -q "$TODAY 01:.*Daily scrape completed" /var/log/jobpal/jobpal.log; then
        echo "✅ 爬虫运行成功"
        grep "$TODAY 01:.*Total jobs found" /var/log/jobpal/jobpal.log | tail -1
    else
        echo "⚠️  爬虫可能未完成或失败"
    fi
else
    echo "⏳ 今天凌晨1点爬虫尚未运行（或已过期）"
fi
echo ""

# 4. 检查最近的错误
echo "4️⃣ 最近的错误 (最后5条):"
grep -i "error\|exception\|failed" /var/log/jobpal/jobpal.log | tail -5 || echo "✅ 无错误"
echo ""

# 5. 检查下次运行时间
echo "5️⃣ 下次定时运行:"
echo "配置: 每天凌晨 01:00 (Asia/Shanghai)"
TOMORROW=$(date -d tomorrow +%Y-%m-%d)
echo "下次运行时间: $TOMORROW 01:00:00"
echo ""

# 6. 最近的日志
echo "6️⃣ 最近的日志 (最后10行):"
tail -10 /var/log/jobpal/jobpal.log
echo ""

ENDSSH

echo "=========================================="
echo "检查完成"
echo "=========================================="
