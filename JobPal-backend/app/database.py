"""
Database connection and session management.
"""
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker, declarative_base
from app.config import get_settings

settings = get_settings()

db_url = settings.db_url
engine_kwargs = {
    "echo": settings.log_level == "debug",
}

if db_url.startswith("sqlite"):
    engine_kwargs["connect_args"] = {"check_same_thread": False}
else:
    engine_kwargs.update({
        "pool_pre_ping": True,  # Test connections before using them (critical for RDS)
        "pool_recycle": 300,     # Recycle connections after 5 minutes (from 10 min, faster recycling)
        "pool_size": 20,         # Increased from 5 to 20 for concurrent scraper operations
        "max_overflow": 30,      # Increased from 10 to 30 (total 50 connections available)
        "pool_timeout": 60,      # Increased from 30 to 60 seconds for getting connection from pool
        "connect_args": {
            "connect_timeout": 30,  # Connection timeout
            "read_timeout": 300,    # 5 minutes read timeout for long queries
            "write_timeout": 300,   # 5 minutes write timeout
            "charset": "utf8mb4",   # Use utf8mb4 for full Unicode support
            "autocommit": False,    # Explicit autocommit control
            "sql_mode": "STRICT_TRANS_TABLES,NO_ZERO_DATE,NO_ZERO_IN_DATE,ERROR_FOR_DIVISION_BY_ZERO",
        }
    })

# Create engine with connection pool settings
# Optimized for Aliyun RDS MySQL with better timeout handling
# 优化后的连接池配置（2024-02-13）：增加连接池大小以支持批量爬虫操作
engine = create_engine(db_url, **engine_kwargs)

# Session factory
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

# Base class for models
Base = declarative_base()


def get_db():
    """Dependency to get database session."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


class DBSessionContext:
    """Context manager for database sessions in synchronous code."""
    
    def __init__(self):
        self.db = None
    
    def __enter__(self):
        # pool_pre_ping=True will automatically test connections before using them
        # No need to manually test here
        self.db = SessionLocal()
        return self.db
    
    def __exit__(self, exc_type, exc_val, exc_tb):
        if self.db:
            try:
                if exc_type:
                    self.db.rollback()
                self.db.close()
            except:
                pass
        return False


def get_db_sync():
    """
    Synchronous context manager to get database session.
    Use this in non-async contexts (like scrapers).
    
    Usage:
        with get_db_sync() as db:
            # use db here
    """
    return DBSessionContext()
