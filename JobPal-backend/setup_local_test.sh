#!/bin/bash
# 设置本地测试环境

set -e

echo "=========================================="
echo "设置本地测试环境"
echo "=========================================="

# 1. 启动本地 MySQL Docker 容器
echo ""
echo "1️⃣ 启动本地 MySQL 容器..."
docker run -d \
  --name mysql-jobpal-test \
  -e MYSQL_ROOT_PASSWORD=Stev970425@ \
  -e MYSQL_USER=stevyin8 \
  -e MYSQL_PASSWORD=Stev970425@ \
  -e MYSQL_DATABASE=jobpal-backend \
  -p 3307:3306 \
  mysql:8.0

echo "等待 MySQL 启动..."
sleep 10

# 2. 测试连接
echo ""
echo "2️⃣ 测试数据库连接..."
docker exec mysql-jobpal-test mysql -ustevyin8 -pStev970425@ -e "SELECT 'MySQL is ready!' as status;"

# 3. 备份原 .env
echo ""
echo "3️⃣ 备份原配置..."
if [ ! -f .env.backup ]; then
    cp .env .env.backup
    echo "✓ 已备份 .env -> .env.backup"
fi

# 4. 创建本地测试配置
echo ""
echo "4️⃣ 创建本地测试配置..."
cat > .env.local << 'EOF'
# 本地测试数据库配置
DB_URL=mysql+pymysql://stevyin8:Stev970425%40@localhost:3307/jobpal-backend

# DashScope API
DASHSCOPE_API_KEY=sk-9fb7e991014d432f880057fcb5a6c442

# AI Model
AI_MODEL_NAME=qwen-flash

# Limits
AI_MONTHLY_CALL_LIMIT_FREE=15
AI_MONTHLY_TOKENS_LIMIT_FREE=50000

# Server
LOG_LEVEL=info
HOST=0.0.0.0
PORT=8000

ALIYUN_ACCESS_KEY_ID=LTAI5t7vPUjEaFEp8jH7Xcko
ALIYUN_ACCESS_KEY_SECRET=jPDCKWXdH3OchgajkZN4uCcxgbBVpR
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001
EOF

# 5. 使用本地配置
cp .env.local .env
echo "✓ 已切换到本地测试配置"

echo ""
echo "=========================================="
echo "✅ 本地测试环境设置完成！"
echo "=========================================="
echo ""
echo "数据库信息："
echo "  主机: localhost:3307"
echo "  用户: stevyin8"
echo "  密码: Stev970425@"
echo "  数据库: jobpal-backend"
echo ""
echo "现在可以运行测试："
echo "  python3 tests/test_scraper.py"
echo ""
echo "恢复线上配置："
echo "  cp .env.backup .env"
echo ""
echo "停止并删除测试数据库："
echo "  docker stop mysql-jobpal-test && docker rm mysql-jobpal-test"
