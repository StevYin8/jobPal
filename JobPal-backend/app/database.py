"""
Database connection and session management.
"""
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker, declarative_base
from app.config import get_settings

settings = get_settings()

# Create engine with connection pool settings
# Optimized for Aliyun RDS MySQL with better timeout handling
engine = create_engine(
    settings.db_url,
    pool_pre_ping=True,  # Test connections before using them (critical for RDS)
    pool_recycle=600,     # Recycle connections after 10 minutes (shorter for long-running tasks)
    pool_size=5,          # Increased pool size for concurrent operations
    max_overflow=10,      # More overflow connections for scrapers
    pool_timeout=30,      # Timeout for getting connection from pool
    echo=settings.log_level == "debug",
    connect_args={
        "connect_timeout": 30,  # Connection timeout
        "read_timeout": 300,    # 5 minutes read timeout for long queries
        "write_timeout": 300,   # 5 minutes write timeout
        "charset": "utf8mb4",   # Use utf8mb4 for full Unicode support
        "autocommit": False,    # Explicit autocommit control
        "sql_mode": "STRICT_TRANS_TABLES,NO_ZERO_DATE,NO_ZERO_IN_DATE,ERROR_FOR_DIVISION_BY_ZERO",
    }
)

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
