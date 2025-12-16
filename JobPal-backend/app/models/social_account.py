"""
Social Account model for third-party login providers.
Supports: Huawei, Apple, WeChat, Alipay, etc.
"""
from datetime import datetime
from sqlalchemy import Column, BigInteger, String, DateTime, ForeignKey, Index, UniqueConstraint
from sqlalchemy.orm import relationship
from app.database import Base


class SocialAccount(Base):
    """
    Social accounts table for storing third-party login information.
    One user can have multiple social accounts (e.g., both Huawei and Apple).
    """
    __tablename__ = "social_accounts"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    
    # Provider info
    provider = Column(String(32), nullable=False)  # 'huawei', 'apple', 'wechat', 'alipay'
    provider_user_id = Column(String(128), nullable=False)  # open_id from provider
    provider_union_id = Column(String(128), nullable=True)  # union_id (optional)
    
    # Timestamps
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    
    # Relationship
    user = relationship("User", back_populates="social_accounts")
    
    __table_args__ = (
        # Ensure unique provider + provider_user_id combination
        UniqueConstraint('provider', 'provider_user_id', name='uq_social_provider_user'),
        Index("idx_social_user_id", "user_id"),
        Index("idx_social_provider", "provider"),
        Index("idx_social_provider_user_id", "provider", "provider_user_id"),
    )
    
    def __repr__(self):
        return f"<SocialAccount(id={self.id}, provider={self.provider}, user_id={self.user_id})>"
