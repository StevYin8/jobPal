#!/bin/bash
# 本地运行 - 部署日志管理到服务器

SERVER="root@120.55.96.42"
REMOTE_PATH="/var/www/jobpal-backend"

echo "🚀 部署日志管理到服务器..."

# 1. 上传脚本文件
echo ""
echo "📤 上传脚本文件..."
scp JobPal-backend/scripts/cleanup_logs.sh $SERVER:$REMOTE_PATH/scripts/
scp JobPal-backend/setup_log_management.sh $SERVER:$REMOTE_PATH/

# 2. 在服务器上执行设置
echo ""
echo "⚙️  在服务器上执行设置..."
ssh $SERVER "cd $REMOTE_PATH && bash setup_log_management.sh"

echo ""
echo "✅ 部署完成！"
echo ""
echo "📊 查看服务器日志状态:"
echo "  ssh $SERVER 'df -h / && du -sh /var/log/jobpal /var/log/supervisor'"
echo ""
echo "🧹 手动触发清理:"
echo "  ssh $SERVER 'bash $REMOTE_PATH/scripts/cleanup_logs.sh'"
