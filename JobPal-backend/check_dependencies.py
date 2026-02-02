#!/usr/bin/env python3
"""
检查爬虫所需的依赖是否已安装
"""
import sys

def check_dependencies():
    """检查依赖"""
    missing = []
    
    # 检查 sshtunnel
    try:
        import sshtunnel
        print("✅ sshtunnel: 已安装")
    except ImportError:
        print("❌ sshtunnel: 未安装")
        missing.append("sshtunnel")
    
    # 检查 playwright
    try:
        import playwright
        print("✅ playwright: 已安装")
    except ImportError:
        print("❌ playwright: 未安装")
        missing.append("playwright")
    
    # 检查 pymysql
    try:
        import pymysql
        print("✅ pymysql: 已安装")
    except ImportError:
        print("❌ pymysql: 未安装")
        missing.append("pymysql")
    
    if missing:
        print("\n缺少以下依赖，请安装:")
        print(f"pip install {' '.join(missing)}")
        if 'playwright' in missing:
            print("\n安装 playwright 后还需要运行:")
            print("playwright install chromium")
        return False
    else:
        print("\n✅ 所有依赖已安装")
        return True

if __name__ == "__main__":
    if not check_dependencies():
        sys.exit(1)
