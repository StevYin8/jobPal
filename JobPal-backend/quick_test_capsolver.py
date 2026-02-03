#!/usr/bin/env python3
"""快速测试 CapSolver 配置"""

import os
import sys
from dotenv import load_dotenv

# 加载环境变量
load_dotenv()

print("=" * 60)
print("CapSolver 配置检查")
print("=" * 60)

# 检查 API Key
api_key = os.getenv("CAPSOLVER_API_KEY")
if api_key:
    print(f"✅ API Key: {api_key[:20]}...")
    print(f"   长度: {len(api_key)} 字符")
else:
    print("❌ CAPSOLVER_API_KEY 未配置")
    sys.exit(1)

# 检查 capsolver-python 是否安装
try:
    import capsolver
    print("✅ capsolver-python 已安装")
    
    # 配置 API Key
    capsolver.api_key = api_key
    print("✅ CapSolver 已初始化")
    
except ImportError:
    print("❌ capsolver-python 未安装")
    print("   运行: pip3 install capsolver-python")
    sys.exit(1)

print("")
print("=" * 60)
print("✅ 配置检查通过！")
print("=" * 60)
print("")
print("下一步：运行完整测试")
print("  python3 tests/scraper/test_scheduled_tasks.py")
print("  选择 2: 测试电鸭定时任务")
