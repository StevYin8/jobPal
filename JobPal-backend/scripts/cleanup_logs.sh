#!/bin/bash
# JobPal 日志清理脚本
# 定期清理旧日志，防止磁盘占满

set -e

LOG_DIR="/var/log/jobpal"
SUPERVISOR_LOG_DIR="/var/log/supervisor"
RETENTION_DAYS=7

echo "=== JobPal 日志清理 $(date '+%Y-%m-%d %H:%M:%S') ==="

# 1. 清理应用日志（超过保留期的）
if [ -d "$LOG_DIR" ]; then
    echo "清理应用日志: $LOG_DIR"
    find "$LOG_DIR" -name "*.log*" -type f -mtime +$RETENTION_DAYS -delete
    find "$LOG_DIR" -name "*.gz" -type f -mtime +$RETENTION_DAYS -delete
    echo "✓ 应用日志清理完成"
else
    echo "⚠ 应用日志目录不存在: $LOG_DIR"
fi

# 2. 清理 supervisor 日志（超过保留期的）
if [ -d "$SUPERVISOR_LOG_DIR" ]; then
    echo "清理 supervisor 日志: $SUPERVISOR_LOG_DIR"
    find "$SUPERVISOR_LOG_DIR" -name "*jobpal*.log*" -type f -mtime +$RETENTION_DAYS -delete
    echo "✓ Supervisor 日志清理完成"
else
    echo "⚠ Supervisor 日志目录不存在: $SUPERVISOR_LOG_DIR"
fi

# 3. 清理压缩的旧日志
echo "清理压缩日志..."
find /var/log -name "*.gz" -type f -mtime +$RETENTION_DAYS -delete 2>/dev/null || true

# 4. 显示当前磁盘使用情况
echo ""
echo "=== 磁盘使用情况 ==="
df -h / | tail -1

# 5. 显示日志目录大小
echo ""
echo "=== 日志目录大小 ==="
if [ -d "$LOG_DIR" ]; then
    du -sh "$LOG_DIR" 2>/dev/null || echo "无法读取"
fi
if [ -d "$SUPERVISOR_LOG_DIR" ]; then
    du -sh "$SUPERVISOR_LOG_DIR" 2>/dev/null || echo "无法读取"
fi

echo ""
echo "✅ 日志清理完成"
