#!/usr/bin/env python3
"""验证环境变量加载"""

import sys
import os
from pathlib import Path

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent))

# 加载 .env
from dotenv import load_dotenv
load_dotenv()

print("=" * 60)
print("环境变量检查")
print("=" * 60)

# 检查 CAPSOLVER_API_KEY
api_key = os.getenv("CAPSOLVER_API_KEY")
if api_key:
    print(f"✅ CAPSOLVER_API_KEY: {api_key[:20]}...")
else:
    print("❌ CAPSOLVER_API_KEY: Not found")

# 检查其他关键变量
db_url = os.getenv("DB_URL")
if db_url:
    print(f"✅ DB_URL: {db_url[:50]}...")
else:
    print("❌ DB_URL: Not found")

print("=" * 60)
