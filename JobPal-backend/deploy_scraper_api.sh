#!/bin/bash
# 快速部署爬虫 API 到服务器

set -e

SERVER="root@47.97.69.177"
REMOTE_DIR="/root/JobPal-backend"

echo "=========================================="
echo "部署爬虫 API 到服务器"
echo "=========================================="

# 1. 上传新文件
echo ""
echo "📤 上传文件..."
scp app/api/routes/admin.py $SERVER:$REMOTE_DIR/app/api/routes/
scp app/api/routes/__init__.py $SERVER:$REMOTE_DIR/app/api/routes/
scp app/main.py $SERVER:$REMOTE_DIR/app/

# 2. 重启服务
echo ""
echo "🔄 重启服务..."
ssh $SERVER << 'EOF'
cd /root/JobPal-backend
sudo systemctl restart jobpal-backend
sleep 3
sudo systemctl status jobpal-backend --no-pager
EOF

echo ""
echo "✅ 部署完成！"
echo ""
echo "测试命令："
echo "  curl http://47.97.69.177:8000/api/admin/scraper/test"
echo ""
echo "本地测试："
echo "  python3 tests/test_scraper_api.py"
