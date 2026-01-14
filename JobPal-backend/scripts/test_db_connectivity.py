#!/usr/bin/env python3
"""Test database connectivity - check if we can actually connect."""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import socket
import time
from app.config import get_settings

def test_network_connectivity(host, port, timeout=5):
    """Test if we can reach the database server."""
    print(f"\n{'='*60}")
    print(f"Testing network connectivity to {host}:{port}")
    print(f"{'='*60}")
    
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        sock.settimeout(timeout)
        result = sock.connect_ex((host, port))
        sock.close()
        
        if result == 0:
            print(f"✅ Network connection successful!")
            return True
        else:
            print(f"❌ Network connection failed! Error code: {result}")
            return False
    except socket.gaierror as e:
        print(f"❌ DNS resolution failed: {e}")
        return False
    except Exception as e:
        print(f"❌ Connection error: {e}")
        return False

def test_mysql_connection():
    """Test MySQL connection using pymysql directly."""
    print(f"\n{'='*60}")
    print("Testing MySQL connection with pymysql")
    print(f"{'='*60}")
    
    try:
        import pymysql
        from app.config import get_settings
        
        settings = get_settings()
        # Parse connection string
        # mysql+pymysql://user:pass@host:port/db
        url = settings.db_url
        if url.startswith("mysql+pymysql://"):
            url = url.replace("mysql+pymysql://", "")
        
        # Extract components
        parts = url.split("@")
        if len(parts) != 2:
            print(f"❌ Invalid connection string format")
            return False
        
        user_pass = parts[0]
        host_db = parts[1]
        
        user, password = user_pass.split(":", 1)
        password = password.replace("%40", "@")  # URL decode
        
        host_port, database = host_db.split("/", 1)
        if ":" in host_port:
            host, port = host_port.split(":")
            port = int(port)
        else:
            host = host_port
            port = 3306
        
        print(f"  Host: {host}")
        print(f"  Port: {port}")
        print(f"  User: {user}")
        print(f"  Database: {database}")
        print(f"  Connecting...")
        
        # Try to connect
        connection = pymysql.connect(
            host=host,
            port=port,
            user=user,
            password=password,
            database=database,
            connect_timeout=10,
            read_timeout=10,
            write_timeout=10,
            charset='utf8mb4'
        )
        
        print(f"✅ MySQL connection successful!")
        
        # Test a simple query
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1 as test, DATABASE() as db, VERSION() as version")
            result = cursor.fetchone()
            print(f"  Test query result: {result[0]}")
            print(f"  Current database: {result[1]}")
            print(f"  MySQL version: {result[2]}")
        
        connection.close()
        return True
        
    except pymysql.err.OperationalError as e:
        print(f"❌ MySQL operational error: {e}")
        print(f"   Error code: {e.args[0]}")
        print(f"   Error message: {e.args[1]}")
        if e.args[0] == 2003:
            print(f"   → Cannot connect to MySQL server (check host/port/firewall)")
        elif e.args[0] == 1045:
            print(f"   → Access denied (check username/password)")
        elif e.args[0] == 1049:
            print(f"   → Unknown database (check database name)")
        return False
    except ImportError:
        print(f"❌ pymysql not installed")
        return False
    except Exception as e:
        print(f"❌ Connection error: {type(e).__name__}: {e}")
        return False

def main():
    """Run connectivity tests."""
    settings = get_settings()
    
    # Parse host and port from connection string
    url = settings.db_url
    if "mysql+pymysql://" in url:
        url = url.replace("mysql+pymysql://", "")
    
    parts = url.split("@")
    if len(parts) == 2:
        host_port = parts[1].split("/")[0]
        if ":" in host_port:
            host, port = host_port.split(":")
            port = int(port)
        else:
            host = host_port
            port = 3306
    else:
        print("❌ Cannot parse connection string")
        return
    
    print("\n" + "="*60)
    print("Database Connectivity Test")
    print("="*60)
    print(f"\nConnection string: {settings.db_url.replace('Stev970425%40', '***')}")
    
    # Test 1: Network connectivity
    network_ok = test_network_connectivity(host, port)
    
    if not network_ok:
        print(f"\n⚠️  Network connectivity failed!")
        print(f"   Possible issues:")
        print(f"   1. Database server is not accessible from your network")
        print(f"   2. Firewall blocking port {port}")
        print(f"   3. Database is in VPC and requires VPN or bastion host")
        print(f"   4. IP whitelist doesn't include your IP")
        print(f"   5. DNS resolution failed")
        return
    
    # Test 2: MySQL connection
    mysql_ok = test_mysql_connection()
    
    if mysql_ok:
        print(f"\n✅ All connectivity tests passed!")
    else:
        print(f"\n⚠️  MySQL connection failed even though network is reachable")
        print(f"   Check:")
        print(f"   1. Username and password are correct")
        print(f"   2. Database name is correct")
        print(f"   3. User has proper permissions")
        print(f"   4. Database server is running")

if __name__ == "__main__":
    main()

