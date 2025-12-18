#!/bin/bash
# 在服务器上运行这个脚本来诊断问题

echo "=== 1. 检查 supervisor 配置 ==="
cat /etc/supervisor/conf.d/jobpal.conf 2>/dev/null || cat /etc/supervisord.d/jobpal.ini 2>/dev/null || echo "找不到配置文件"

echo -e "\n=== 2. 检查服务状态 ==="
supervisorctl status jobpal

echo -e "\n=== 3. 检查进程 ==="
ps aux | grep -E "uvicorn|python.*jobpal" | grep -v grep

echo -e "\n=== 4. 检查端口监听 ==="
netstat -tlnp | grep 8000 || ss -tlnp | grep 8000

echo -e "\n=== 5. 检查最近的日志 ==="
ls -la /var/log/supervisor/ | grep jobpal
tail -50 /var/log/supervisor/jobpal-stdout.log 2>/dev/null || echo "没有 stdout 日志"
tail -50 /var/log/supervisor/jobpal-stderr.log 2>/dev/null || echo "没有 stderr 日志"

echo -e "\n=== 6. 检查后端目录 ==="
ls -la /var/www/jobpal-backend/

echo -e "\n=== 7. 尝试手动启动测试 ==="
cd /var/www/jobpal-backend
source venv/bin/activate 2>/dev/null || source .venv/bin/activate 2>/dev/null
python -c "from app.main import app; print('✅ 应用导入成功')" 2>&1
