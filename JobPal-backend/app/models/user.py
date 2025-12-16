"""
User model for anonymous users.
"""
from datetime import datetime
from sqlalchemy import Column, BigInteger, String, DateTime, Boolean, Index
from app.database import Base


class User(Base):
    """
    Users table for storing user information.
    Users are identified by anonymous_id (UUID from iOS Keychain) or phone number.
    """
    __tablename__ = "users"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    anonymous_id = Column(String(64), unique=True, nullable=False, index=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    last_ip = Column(String(64), nullable=True)
    last_seen_at = Column(DateTime, nullable=True)
    platform = Column(String(32), nullable=True)  # 'ios', 'harmony'
    app_version = Column(String(32), nullable=True)  # e.g., '1.0.3'
    is_pro = Column(Boolean, default=False)  # Reserved for future use
    pro_type = Column(String(32), nullable=True)  # 'lifetime', 'monthly', etc.
    pro_expire_at = Column(DateTime, nullable=True)
    
    # Phone login fields
    phone = Column(String(20), unique=True, nullable=True, index=True)
    phone_verified = Column(Boolean, default=False)
    nickname = Column(String(64), nullable=True)
    avatar_url = Column(String(512), nullable=True)
    
    # Huawei Account login fields
    huawei_open_id = Column(String(128), unique=True, nullable=True, index=True)
    huawei_union_id = Column(String(128), nullable=True)
    
    __table_args__ = (
        Index("idx_users_anonymous_id", "anonymous_id"),
        Index("idx_users_phone", "phone"),
        Index("idx_users_huawei_open_id", "huawei_open_id"),
    )
    
    def __repr__(self):
        return f"<User(id={self.id}, anonymous_id={self.anonymous_id})>"
