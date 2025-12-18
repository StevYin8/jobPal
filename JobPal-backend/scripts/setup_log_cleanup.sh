#!/bin/bash
# 设置日志清理定时任务
# 在服务器上运行一次即可

set -e

echo "=== 设置 JobPal 日志自动清理 ==="

# 1. 确保清理脚本可执行
SCRIPT_PATH="/var/www/jobpal-backend/scripts/cleanup_logs.sh"
if [ ! -f "$SCRIPT_PATH" ]; then
    echo "❌ 清理脚本不存在: $SCRIPT_PATH"
    exit 1
fi

chmod +x "$SCRIPT_PATH"
echo "✓ 清理脚本已设置为可执行"

# 2. 添加到 crontab（每天凌晨 3 点执行）
CRON_JOB="0 3 * * * $SCRIPT_PATH >> /var/log/jobpal-cleanup.log 2>&1"

# 检查是否已存在
if crontab -l 2>/dev/null | grep -q "cleanup_logs.sh"; then
    echo "⚠ Cron 任务已存在，跳过添加"
else
    # 添加新的 cron 任务
    (crontab -l 2>/dev/null; echo "$CRON_JOB") | crontab -
    echo "✓ Cron 任务已添加: 每天凌晨 3 点执行日志清理"
fi

# 3. 显示当前的 cron 任务
echo ""
echo "=== 当前 Cron 任务 ==="
crontab -l | grep -E "cleanup|jobpal" || echo "无相关任务"

# 4. 测试运行一次
echo ""
echo "=== 测试运行清理脚本 ==="
bash "$SCRIPT_PATH"

echo ""
echo "✅ 日志自动清理设置完成！"
echo "   - 清理脚本: $SCRIPT_PATH"
echo "   - 执行时间: 每天凌晨 3:00"
echo "   - 保留天数: 7 天"
echo "   - 清理日志: /var/log/jobpal-cleanup.log"
