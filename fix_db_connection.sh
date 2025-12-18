#!/bin/bash
# 在服务器上运行 - 临时切换到 SQLite

cd /var/www/jobpal-backend

# 备份原 .env
cp .env .env.backup

# 修改为使用 SQLite
sed -i 's|^DB_URL=.*|DB_URL=sqlite:///./jobpal.db|' .env

echo "已切换到 SQLite 数据库"
echo "重启服务..."
supervisorctl restart jobpal
sleep 3
supervisorctl status jobpal

echo "检查端口..."
netstat -tlnp | grep 8000

echo "如果端口 8000 出现，说明问题解决！"
echo "如果还是没有，运行: supervisorctl tail jobpal stderr"
