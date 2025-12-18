#!/bin/bash
# 完整诊断脚本 - 在服务器上运行

echo "=== 检查端口占用 ==="
lsof -i :8000 || echo "端口 8000 没有被监听"

echo -e "\n=== 检查 Python 进程 ==="
ps aux | grep python | grep -v grep

echo -e "\n=== 查看 supervisor 配置 ==="
find /etc -name "*jobpal*" -type f 2>/dev/null | while read f; do
    echo "--- $f ---"
    cat "$f"
done

echo -e "\n=== 查看 supervisor 日志目录 ==="
ls -lah /var/log/supervisor/ 2>/dev/null || ls -lah /var/log/ | grep super

echo -e "\n=== 尝试查看所有可能的日志 ==="
find /var/log -name "*jobpal*" -type f 2>/dev/null | while read f; do
    echo "--- $f (最后 20 行) ---"
    tail -20 "$f"
done

echo -e "\n=== 检查后端目录和虚拟环境 ==="
cd /var/www/jobpal-backend 2>/dev/null || cd /root/jobpal-backend 2>/dev/null || cd ~/jobpal-backend 2>/dev/null
pwd
ls -la
echo "虚拟环境:"
ls -la venv/bin/python* 2>/dev/null || ls -la .venv/bin/python* 2>/dev/null || echo "找不到虚拟环境"

echo -e "\n=== 尝试手动启动（测试 5 秒）==="
cd /var/www/jobpal-backend 2>/dev/null || cd /root/jobpal-backend 2>/dev/null
if [ -f "venv/bin/activate" ]; then
    source venv/bin/activate
elif [ -f ".venv/bin/activate" ]; then
    source .venv/bin/activate
fi

# 测试能否导入应用
python3 -c "
import sys
sys.path.insert(0, '.')
try:
    from app.main import app
    print('✅ 应用导入成功')
except Exception as e:
    print(f'❌ 应用导入失败: {e}')
    import traceback
    traceback.print_exc()
" 2>&1

echo -e "\n=== 检查环境变量 ==="
if [ -f ".env" ]; then
    echo "找到 .env 文件"
    grep -E "^(DB_URL|DASHSCOPE_API_KEY|HOST|PORT)=" .env | sed 's/=.*/=***/'
else
    echo "❌ 没有找到 .env 文件"
fi
