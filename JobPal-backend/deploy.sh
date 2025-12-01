#!/bin/bash

# JobPal 后端一键部署脚本
# 使用方法: ./deploy.sh

SERVER="root@120.55.96.42"
REMOTE_PATH="/var/www/jobpal-backend"

echo "🚀 开始部署 JobPal 后端..."

# 1. 打包代码
echo "📦 打包代码..."
tar -czvf jobpal-backend.tar.gz --exclude='venv' --exclude='*.db' --exclude='__pycache__' --exclude='.git' --exclude='deploy.sh' --exclude='*.tar.gz' .

# 2. 上传到服务器
echo "📤 上传到服务器..."
scp jobpal-backend.tar.gz $SERVER:$REMOTE_PATH/

# 3. 远程解压并重启服务
echo "🔄 重启服务..."
ssh $SERVER "cd $REMOTE_PATH && tar -xzf jobpal-backend.tar.gz && rm jobpal-backend.tar.gz && supervisorctl restart jobpal"

# 4. 清理本地打包文件
rm jobpal-backend.tar.gz

echo "✅ 部署完成！"
echo "🔗 API 地址: http://120.55.96.42:8000/api/health"
