#!/bin/bash
# 配置 supervisor 日志轮转
# 防止 supervisor 日志无限增长

set -e

echo "=== 配置 Supervisor 日志轮转 ==="

# 查找 supervisor 配置文件
SUPERVISOR_CONF=$(find /etc -name "*jobpal*.conf" -o -name "*jobpal*.ini" 2>/dev/null | head -1)

if [ -z "$SUPERVISOR_CONF" ]; then
    echo "❌ 找不到 supervisor 配置文件"
    exit 1
fi

echo "找到配置文件: $SUPERVISOR_CONF"

# 备份原配置
cp "$SUPERVISOR_CONF" "${SUPERVISOR_CONF}.backup.$(date +%Y%m%d)"
echo "✓ 已备份配置文件"

# 检查并添加日志轮转配置
if grep -q "stdout_logfile_maxbytes" "$SUPERVISOR_CONF"; then
    echo "⚠ 日志轮转配置已存在"
else
    echo ""
    echo "添加以下配置到 $SUPERVISOR_CONF:"
    echo "----------------------------------------"
    cat << 'EOF'
stdout_logfile_maxbytes=50MB
stdout_logfile_backups=10
stderr_logfile_maxbytes=50MB
stderr_logfile_backups=10
EOF
    echo "----------------------------------------"
    echo ""
    echo "请手动编辑配置文件添加上述配置，然后运行:"
    echo "  supervisorctl reread"
    echo "  supervisorctl update"
fi

# 显示当前配置
echo ""
echo "=== 当前 Supervisor 配置 ==="
cat "$SUPERVISOR_CONF"

echo ""
echo "✅ 配置完成"
