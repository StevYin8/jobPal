"""
User model for all users.
Supports multiple login providers: anonymous, huawei, apple, wechat, alipay, phone.
"""
from datetime import datetime
from sqlalchemy import Column, BigInteger, String, DateTime, Boolean, Index, UniqueConstraint, Text
from app.database import Base


class User(Base):
    """
    Users table for storing user information.
    One user = one record. Phone number is the ultimate unique identifier for account merging.

    Login flow:
    - Anonymous: provider='anonymous', provider_user_id=device_uuid
    - Huawei: provider='huawei', provider_user_id=open_id
    - Apple: provider='apple', provider_user_id=apple_user_id
    - WeChat: provider='wechat', provider_user_id=openid
    - Alipay: provider='alipay', provider_user_id=user_id
    - Phone: provider='phone', provider_user_id=phone_number
    """
    __tablename__ = "users"

    id = Column(BigInteger, primary_key=True, autoincrement=True)

    # Login provider info
    provider = Column(String(32), nullable=False, default='anonymous')
    provider_user_id = Column(String(128), nullable=False)
    provider_union_id = Column(String(128), nullable=True)

    # Phone as ultimate unique identifier (for account merging)
    phone = Column(String(20), unique=True, nullable=True, index=True)
    phone_verified = Column(Boolean, default=False)
    password_hash = Column(String(256), nullable=True)  # 密码哈希

    # User profile
    nickname = Column(String(64), nullable=True)
    avatar_url = Column(String(512), nullable=True)
    email = Column(String(128), unique=True, nullable=True, index=True)
    email_verified = Column(Boolean, default=False)
    job_intention = Column(String(128), nullable=True)
    job_intention_detail = Column(Text, nullable=True)
    career_profile_data = Column(Text, nullable=True)  # JSON存储完整职业档案
    resume_library_data = Column(Text, nullable=True)  # JSON存储账号级简历库（含文件内容）
    ai_consent = Column(Boolean, nullable=False, default=False)
    ai_consent_date = Column(DateTime, nullable=True)

    # Subscription info
    is_pro = Column(Boolean, default=False)
    pro_type = Column(String(32), nullable=True)
    pro_expire_at = Column(DateTime, nullable=True)

    # Device/session info
    device_platform = Column(String(32), nullable=True)
    app_version = Column(String(32), nullable=True)
    last_ip = Column(String(64), nullable=True)
    last_seen_at = Column(DateTime, nullable=True)

    # Timestamps
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        UniqueConstraint('provider', 'provider_user_id', name='uq_provider_user'),
        Index("idx_users_provider_user", "provider", "provider_user_id"),
        Index("idx_users_phone", "phone"),
        Index("idx_users_email", "email"),
    )

    def __repr__(self):
        return f"<User(id={self.id}, provider={self.provider})>"
