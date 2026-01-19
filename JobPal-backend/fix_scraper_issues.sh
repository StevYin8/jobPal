#!/bin/bash
# 修复爬虫定时任务问题

set -e

SERVER="root@47.76.137.150"
REMOTE_DIR="/var/www/jobpal-backend"

echo "=========================================="
echo "修复爬虫定时任务问题"
echo "=========================================="
echo ""

# 问题分析:
# 1. 15号后没有定时任务日志 - 可能是应用重启后scheduler没有启动
# 2. 所有HTTP请求失败 - 可能是SSL/网络问题

echo "📋 修复步骤:"
echo "1. 上传诊断脚本并运行"
echo "2. 上传修复后的爬虫文件"
echo "3. 上传网络测试脚本"
echo "4. 重启应用确保 scheduler 运行"
echo "5. 运行网络测试"
echo ""

# 1. 先在服务器上运行诊断
echo "1️⃣ 运行诊断脚本..."
scp diagnose_scraper_issue.sh $SERVER:$REMOTE_DIR/
ssh $SERVER "cd $REMOTE_DIR && chmod +x diagnose_scraper_issue.sh && ./diagnose_scraper_issue.sh" > diagnosis_output.txt
echo "✅ 诊断完成，结果已保存到 diagnosis_output.txt"
echo ""
echo "诊断摘要:"
tail -20 diagnosis_output.txt
echo ""

# 2. 上传修复后的文件
echo "2️⃣ 上传修复后的爬虫文件..."
scp app/services/scraper/sources/v2ex.py $SERVER:$REMOTE_DIR/app/services/scraper/sources/
echo "✅ v2ex.py 已上传"
echo ""

# 3. 上传测试脚本
echo "3️⃣ 上传网络测试脚本..."
scp test_v2ex_connection.py $SERVER:$REMOTE_DIR/
echo "✅ test_v2ex_connection.py 已上传"
echo ""

# 4. 重启应用
echo "4️⃣ 重启应用..."
ssh $SERVER << 'ENDSSH'
cd /var/www/jobpal-backend

# 重启服务
echo "正在重启 jobpal 服务..."
supervisorctl restart jobpal

# 等待启动
sleep 5

# 检查状态
echo ""
echo "📊 应用状态:"
supervisorctl status jobpal

# 检查日志
echo ""
echo "📋 最新日志 (最后30行):"
tail -30 /var/log/jobpal/jobpal.log

# 检查 scheduler 是否启动
echo ""
echo "🔍 检查 Scheduler 启动状态:"
if grep -q "Scraper scheduler started" /var/log/jobpal/jobpal.log; then
    echo "✅ Scheduler 已启动"
    grep "Scraper scheduler started" /var/log/jobpal/jobpal.log | tail -1
else
    echo "❌ 未找到 Scheduler 启动日志"
fi

ENDSSH

echo ""

# 5. 运行网络测试
echo "5️⃣ 运行网络连接测试..."
ssh $SERVER << 'ENDSSH'
cd /var/www/jobpal-backend
source venv/bin/activate

echo "开始测试 V2EX 连接..."
python test_v2ex_connection.py 2>&1 | tee network_test_output.txt

echo ""
echo "网络测试完成，查看结果:"
tail -50 network_test_output.txt

ENDSSH

echo ""
echo "=========================================="
echo "✅ 修复完成"
echo "=========================================="
echo ""
echo "📝 后续步骤:"
echo "1. 查看诊断结果: cat diagnosis_output.txt"
echo "2. 等待明天凌晨1点查看定时任务是否运行"
echo "3. 或者手动触发测试:"
echo "   curl -X POST http://47.76.137.150:8000/api/admin/scrape/trigger"
echo "4. 查看实时日志:"
echo "   ssh $SERVER 'tail -f /var/log/jobpal/jobpal.log'"
echo ""
echo "📊 检查明天的定时任务:"
echo "   ssh $SERVER \"grep '$(date -d tomorrow +%Y-%m-%d) 01:' /var/log/jobpal/jobpal.log\""
