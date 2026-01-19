#!/bin/bash
# 应用数据库迁移脚本

echo "======================================"
echo "应用数据库迁移"
echo "======================================"

# 读取数据库配置
source .env

# 提取数据库连接信息
DB_URL=$(grep "^DB_URL=" .env | cut -d '=' -f2-)

# 解析连接字符串
# 格式: mysql+pymysql://user:password@host:port/database
DB_INFO=$(echo $DB_URL | sed 's/mysql+pymysql:\/\///' | sed 's/@/ /' | sed 's/:/ /g' | sed 's/\// /g')
read -r DB_USER DB_PASS DB_HOST DB_PORT DB_NAME <<< "$DB_INFO"

echo "数据库信息:"
echo "  Host: $DB_HOST"
echo "  Port: $DB_PORT"
echo "  Database: $DB_NAME"
echo "  User: $DB_USER"
echo ""

# 执行迁移
echo "执行迁移: migrations/add_company_address.sql"
mysql -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" -p"$DB_PASS" "$DB_NAME" < migrations/add_company_address.sql

if [ $? -eq 0 ]; then
    echo "✅ 迁移成功"
else
    echo "❌ 迁移失败"
    exit 1
fi

echo ""
echo "======================================"
echo "迁移完成"
echo "======================================"
