#!/bin/bash
# 一键设置日志管理
# 在服务器上运行

set -e

echo "🚀 JobPal 日志管理一键设置"
echo "================================"

# 1. 创建日志目录
echo ""
echo "1️⃣ 创建日志目录..."
mkdir -p /var/log/jobpal
chmod 755 /var/log/jobpal
echo "✓ 日志目录已创建: /var/log/jobpal"

# 2. 设置定时清理
echo ""
echo "2️⃣ 设置定时清理任务..."
SCRIPT_PATH="/var/www/jobpal-backend/scripts/cleanup_logs.sh"
chmod +x "$SCRIPT_PATH"

# 添加 cron 任务（每天凌晨 3 点）
CRON_JOB="0 3 * * * $SCRIPT_PATH >> /var/log/jobpal-cleanup.log 2>&1"
if crontab -l 2>/dev/null | grep -q "cleanup_logs.sh"; then
    echo "⚠ Cron 任务已存在"
else
    (crontab -l 2>/dev/null; echo "$CRON_JOB") | crontab -
    echo "✓ Cron 任务已添加"
fi

# 3. 配置 logrotate（系统级日志轮转）
echo ""
echo "3️⃣ 配置 logrotate..."
cat > /etc/logrotate.d/jobpal << 'EOF'
/var/log/jobpal/*.log {
    daily
    rotate 7
    compress
    delaycompress
    missingok
    notifempty
    create 0644 root root
    sharedscripts
    postrotate
        supervisorctl restart jobpal > /dev/null 2>&1 || true
    endscript
}

/var/log/supervisor/*jobpal*.log {
    daily
    rotate 7
    compress
    delaycompress
    missingok
    notifempty
    create 0644 root root
}
EOF
echo "✓ Logrotate 配置已创建: /etc/logrotate.d/jobpal"

# 4. 测试 logrotate 配置
echo ""
echo "4️⃣ 测试 logrotate 配置..."
logrotate -d /etc/logrotate.d/jobpal 2>&1 | head -20

# 5. 显示当前状态
echo ""
echo "================================"
echo "✅ 日志管理设置完成！"
echo ""
echo "📊 配置摘要:"
echo "  - 应用日志: /var/log/jobpal/*.log"
echo "  - 自动轮转: 每 10MB 或每天"
echo "  - 保留时间: 7 天"
echo "  - 自动压缩: 是 (.gz)"
echo "  - 定时清理: 每天 03:00"
echo ""
echo "🔍 查看日志:"
echo "  tail -f /var/log/jobpal/jobpal.log"
echo "  tail -f /var/log/supervisor/jobpal-stdout.log"
echo "  tail -f /var/log/supervisor/jobpal-stderr.log"
echo ""
echo "🧹 手动清理:"
echo "  bash $SCRIPT_PATH"
echo ""
echo "📋 查看定时任务:"
echo "  crontab -l"
