#!/bin/bash
# 快速诊断 - 在服务器上运行

echo "=== 1. 停止当前服务 ==="
supervisorctl stop jobpal
sleep 2

echo -e "\n=== 2. 查看 supervisor 配置 ==="
cat /etc/supervisor/conf.d/jobpal.conf 2>/dev/null || cat /etc/supervisord.d/jobpal.ini 2>/dev/null

echo -e "\n=== 3. 进入后端目录并激活虚拟环境 ==="
cd /var/www/jobpal-backend
source venv/bin/activate

echo -e "\n=== 4. 测试数据库连接 ==="
python3 << 'PYEOF'
import sys
sys.path.insert(0, '.')

print("测试导入配置...")
try:
    from app.config import get_settings
    settings = get_settings()
    print(f"✅ 配置加载成功")
    print(f"   DB_URL: {settings.db_url[:50]}...")
    print(f"   HOST: {settings.host}")
    print(f"   PORT: {settings.port}")
except Exception as e:
    print(f"❌ 配置加载失败: {e}")
    import traceback
    traceback.print_exc()
    sys.exit(1)

print("\n测试数据库连接...")
try:
    from app.database import engine
    with engine.connect() as conn:
        result = conn.execute("SELECT 1")
        print("✅ 数据库连接成功")
except Exception as e:
    print(f"❌ 数据库连接失败: {e}")
    import traceback
    traceback.print_exc()

print("\n测试应用导入...")
try:
    from app.main import app
    print("✅ 应用导入成功")
except Exception as e:
    print(f"❌ 应用导入失败: {e}")
    import traceback
    traceback.print_exc()
    sys.exit(1)

print("\n测试 DashScope API...")
try:
    import os
    api_key = os.getenv('DASHSCOPE_API_KEY')
    if api_key:
        print(f"✅ DASHSCOPE_API_KEY 已配置: {api_key[:10]}...")
    else:
        print("⚠️  DASHSCOPE_API_KEY 未配置")
except Exception as e:
    print(f"❌ 检查失败: {e}")

print("\n所有测试完成！")
PYEOF

echo -e "\n=== 5. 如果上面都成功，尝试手动启动服务（按 Ctrl+C 停止）==="
echo "运行命令: uvicorn app.main:app --host 0.0.0.0 --port 8000"
echo "如果成功启动，你会看到 'Application startup complete'"
echo "然后按 Ctrl+C 停止，再用 supervisorctl start jobpal 启动"
