#!/bin/bash
# 修复并部署到服务器

SERVER="root@120.55.96.42"
REMOTE_DIR="/var/www/jobpal-backend"

echo "=========================================="
echo "修复并部署后端代码"
echo "=========================================="

echo ""
echo "📤 上传修复的文件..."

# 上传修复的 scheduler.py
scp app/services/scheduler.py $SERVER:$REMOTE_DIR/app/services/

# 上传新的 admin.py
scp app/api/routes/admin.py $SERVER:$REMOTE_DIR/app/api/routes/

# 上传更新的 __init__.py
scp app/api/routes/__init__.py $SERVER:$REMOTE_DIR/app/api/routes/

# 上传更新的 main.py
scp app/main.py $SERVER:$REMOTE_DIR/app/

echo ""
echo "✅ 文件上传完成"

echo ""
echo "🔄 重启服务..."
ssh $SERVER << 'EOF'
cd /var/www/jobpal-backend

# 测试语法
echo "检查 Python 语法..."
source venv/bin/activate
python -m py_compile app/services/scheduler.py
python -m py_compile app/api/routes/admin.py
python -m py_compile app/main.py

if [ $? -eq 0 ]; then
    echo "✓ 语法检查通过"
    
    # 重启服务
    supervisorctl restart jobpal
    sleep 3
    
    # 检查状态
    supervisorctl status jobpal
    
    # 测试 API
    echo ""
    echo "测试 API..."
    curl -s http://localhost:8000/api/health | head -20
else
    echo "✗ 语法检查失败，不重启服务"
    exit 1
fi
EOF

echo ""
echo "=========================================="
echo "✅ 部署完成！"
echo "=========================================="
echo ""
echo "测试命令："
echo "  curl http://120.55.96.42:8000/api/health"
echo "  curl http://120.55.96.42:8000/api/admin/scraper/test"
