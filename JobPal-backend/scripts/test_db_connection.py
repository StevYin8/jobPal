#!/usr/bin/env python3
"""
Test database connection script.
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from sqlalchemy import create_engine, text
from app.config import get_settings
import time

def test_connection(db_url: str, label: str = ""):
    """Test database connection with given URL."""
    print(f"\n{'='*60}")
    print(f"Testing connection: {label}")
    print(f"URL: {db_url.replace('Stev970425%40', '***')}")  # Hide password
    print(f"{'='*60}")
    
    try:
        engine = create_engine(
            db_url,
            pool_pre_ping=True,
            pool_recycle=3600,
            connect_args={
                "connect_timeout": 10,
                "read_timeout": 10,
                "write_timeout": 10,
            }
        )
        
        # Test connection
        print("1. Testing basic connection...")
        with engine.connect() as conn:
            result = conn.execute(text("SELECT 1 as test"))
            row = result.fetchone()
            print(f"   ✅ Connection successful! Result: {row[0]}")
        
        # Test query
        print("2. Testing query...")
        with engine.connect() as conn:
            result = conn.execute(text("SELECT DATABASE() as db_name, VERSION() as version"))
            row = result.fetchone()
            print(f"   ✅ Query successful!")
            print(f"   Database: {row[0]}")
            print(f"   MySQL Version: {row[1]}")
        
        # Test session
        print("3. Testing session...")
        from sqlalchemy.orm import sessionmaker
        SessionLocal = sessionmaker(bind=engine)
        db = SessionLocal()
        try:
            result = db.execute(text("SELECT COUNT(*) as count FROM jobs"))
            row = result.fetchone()
            print(f"   ✅ Session test successful! Jobs count: {row[0]}")
        finally:
            db.close()
        
        print(f"\n✅ All tests passed for {label}!")
        return True
        
    except Exception as e:
        print(f"\n❌ Connection failed: {e}")
        print(f"   Error type: {type(e).__name__}")
        return False

def main():
    """Test multiple database URLs."""
    settings = get_settings()
    
    # Test 1: Current config URL
    print("\n" + "="*60)
    print("TEST 1: Current Configuration")
    print("="*60)
    test_connection(settings.db_url, "Current Config")
    
    # Test 2: User provided URL (note: hostname might be different)
    user_url = "mysql+pymysql://stevyin8:Stev970425%40@rm-bp1dk0emp38whi3z3.mysql.rds.aliyuncs.com:3306/jobpal-backend"
    print("\n" + "="*60)
    print("TEST 2: User Provided URL")
    print("="*60)
    print("⚠️  Note: Hostname in user URL is slightly different")
    print(f"   Config: rm-bp1dk0emp38whi3z39o.mysql.rds.aliyuncs.com")
    print(f"   User:   rm-bp1dk0emp38whi3z3.mysql.rds.aliyuncs.com")
    test_connection(user_url, "User Provided")
    
    # Test 3: Test connection pool behavior
    print("\n" + "="*60)
    print("TEST 3: Connection Pool Test")
    print("="*60)
    try:
        engine = create_engine(
            settings.db_url,
            pool_pre_ping=True,
            pool_recycle=3600,
            pool_size=5,
            max_overflow=10,
        )
        
        print("Creating multiple connections to test pool...")
        connections = []
        for i in range(3):
            conn = engine.connect()
            result = conn.execute(text("SELECT 1"))
            connections.append(conn)
            print(f"   ✅ Connection {i+1} created")
        
        print("Closing connections...")
        for conn in connections:
            conn.close()
        
        print("✅ Connection pool test passed!")
        
    except Exception as e:
        print(f"❌ Connection pool test failed: {e}")

if __name__ == "__main__":
    main()

