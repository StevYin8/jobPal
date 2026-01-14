#!/usr/bin/env python3
"""Diagnose database connection issues."""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

print("="*60)
print("Database Connection Diagnosis")
print("="*60)

# 1. Check config
from app.config import get_settings
settings = get_settings()
print(f"\n1. Database URL:")
print(f"   {settings.db_url.replace('Stev970425%40', '***')}")

# Parse host
url = settings.db_url.replace("mysql+pymysql://", "")
user_pass, host_db = url.split("@")
host_port = host_db.split("/")[0]
if ":" in host_port:
    host, port = host_port.split(":")
    port = int(port)
else:
    host = host_port
    port = 3306

print(f"\n2. Connection details:")
print(f"   Host: {host}")
print(f"   Port: {port}")

# 2. Test network connectivity
print(f"\n3. Testing network connectivity...")
import socket
try:
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.settimeout(5)
    result = sock.connect_ex((host, port))
    sock.close()
    if result == 0:
        print(f"   ✅ Port {port} is reachable")
    else:
        print(f"   ❌ Port {port} is NOT reachable (error code: {result})")
        print(f"   → This means the database server is not accessible from your network")
        print(f"   → Possible reasons:")
        print(f"     1. Database is in VPC and requires VPN/bastion host")
        print(f"     2. Firewall blocking the connection")
        print(f"     3. IP whitelist doesn't include your IP")
        print(f"     4. Database doesn't have public endpoint enabled")
except Exception as e:
    print(f"   ❌ Network test failed: {e}")

# 3. Test MySQL connection
print(f"\n4. Testing MySQL connection...")
try:
    import pymysql
    
    user, password = user_pass.split(":", 1)
    password = password.replace("%40", "@")
    database = host_db.split("/", 1)[1]
    
    print(f"   Connecting...")
    conn = pymysql.connect(
        host=host,
        port=port,
        user=user,
        password=password,
        database=database,
        connect_timeout=10,
        read_timeout=30,
        write_timeout=30
    )
    
    print(f"   ✅ Connection established!")
    
    # Test query
    with conn.cursor() as cursor:
        cursor.execute("SELECT 1, DATABASE(), VERSION(), NOW()")
        row = cursor.fetchone()
        print(f"   Test query successful:")
        print(f"     - Test value: {row[0]}")
        print(f"     - Database: {row[1]}")
        print(f"     - MySQL version: {row[2]}")
        print(f"     - Server time: {row[3]}")
    
    # Check wait_timeout
    with conn.cursor() as cursor:
        cursor.execute("SHOW VARIABLES LIKE 'wait_timeout'")
        row = cursor.fetchone()
        if row:
            wait_timeout = int(row[1])
            print(f"   MySQL wait_timeout: {wait_timeout} seconds")
            if wait_timeout < 300:
                print(f"   ⚠️  wait_timeout is quite short ({wait_timeout}s)")
                print(f"      Consider increasing it if you have long-running queries")
    
    conn.close()
    print(f"   ✅ All tests passed!")
    
except pymysql.err.OperationalError as e:
    print(f"   ❌ MySQL connection failed!")
    print(f"   Error code: {e.args[0]}")
    print(f"   Error message: {e.args[1]}")
    
    if e.args[0] == 2003:
        print(f"\n   → Cannot connect to MySQL server")
        print(f"   → Check:")
        print(f"     1. Is the database server running?")
        print(f"     2. Is port {port} accessible? (see network test above)")
        print(f"     3. Is your IP whitelisted in RDS security group?")
        print(f"     4. Does the database have a public endpoint?")
        print(f"     5. If VPC, do you need VPN or bastion host?")
    elif e.args[0] == 2013:
        print(f"\n   → Lost connection to MySQL server during query")
        print(f"   → This usually means:")
        print(f"     1. Network connection is unstable")
        print(f"     2. MySQL wait_timeout is too short")
        print(f"     3. Query takes too long")
        print(f"     4. Connection pool issue")
    elif e.args[0] == 1045:
        print(f"\n   → Access denied")
        print(f"   → Check username and password")
    elif e.args[0] == 1049:
        print(f"\n   → Unknown database")
        print(f"   → Check database name")
    else:
        print(f"\n   → Unknown error, check MySQL server logs")
        
except ImportError:
    print(f"   ❌ pymysql not installed")
except Exception as e:
    print(f"   ❌ Unexpected error: {type(e).__name__}: {e}")

print("\n" + "="*60)
print("Diagnosis complete")
print("="*60)

