#!/bin/bash
# 检查 job_scrape_logs 表结构

echo "连接数据库并检查表结构..."

# 使用 SSH 隧道连接数据库
ssh -i  \
    -L 3307:localhost:3306 \
    root@120.55.96.42 \
    -N &

SSH_PID=$!
echo "SSH 隧道 PID: $SSH_PID"

# 等待隧道建立
sleep 2

# 检查表结构
mysql -h 127.0.0.1 -P 3307 -u stevyin8 -p'REDACTED' jobpal-backend -e "DESCRIBE job_scrape_logs;"

# 关闭 SSH 隧道
kill $SSH_PID
echo "SSH 隧道已关闭"
