#!/usr/bin/env python3
"""Simple database connection test."""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

print("="*60)
print("Database Connection Test")
print("="*60)

# Test 1: Import and check config
try:
    from app.config import get_settings
    settings = get_settings()
    print(f"\n1. Config loaded:")
    print(f"   DB URL: {settings.db_url.replace('Stev970425%40', '***')}")
except Exception as e:
    print(f"❌ Failed to load config: {e}")
    sys.exit(1)

# Test 2: Try pymysql directly
print(f"\n2. Testing pymysql connection...")
try:
    import pymysql
    
    # Parse connection string
    url = settings.db_url.replace("mysql+pymysql://", "")
    user_pass, host_db = url.split("@")
    user, password = user_pass.split(":", 1)
    password = password.replace("%40", "@")
    
    host_port, database = host_db.split("/", 1)
    if ":" in host_port:
        host, port = host_port.split(":")
        port = int(port)
    else:
        host = host_port
        port = 3306
    
    print(f"   Connecting to {host}:{port}...")
    
    conn = pymysql.connect(
        host=host,
        port=port,
        user=user,
        password=password,
        database=database,
        connect_timeout=10
    )
    
    print(f"   ✅ Connection successful!")
    
    with conn.cursor() as cursor:
        cursor.execute("SELECT 1, DATABASE(), VERSION()")
        row = cursor.fetchone()
        print(f"   Test: {row[0]}, DB: {row[1]}, Version: {row[2]}")
    
    conn.close()
    
except pymysql.err.OperationalError as e:
    print(f"   ❌ Connection failed: {e}")
    print(f"   Error code: {e.args[0]}")
    if e.args[0] == 2003:
        print(f"   → Cannot connect to server (check network/firewall/whitelist)")
    elif e.args[0] == 2013:
        print(f"   → Lost connection during query (check timeout settings)")
    elif e.args[0] == 1045:
        print(f"   → Access denied (check username/password)")
except Exception as e:
    print(f"   ❌ Error: {type(e).__name__}: {e}")

print("\n" + "="*60)
