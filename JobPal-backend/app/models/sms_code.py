"""
SMS verification code model.
"""
from datetime import datetime
from sqlalchemy import Column, BigInteger, String, DateTime, Boolean, Index
from app.database import Base


class SmsCode(Base):
    """
    SMS verification codes table.
    """
    __tablename__ = "sms_codes"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    phone = Column(String(20), nullable=False, index=True)
    code = Column(String(6), nullable=False)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    expires_at = Column(DateTime, nullable=False)
    used = Column(Boolean, default=False)
    ip_address = Column(String(64), nullable=True)
    
    __table_args__ = (
        Index("idx_sms_codes_phone_created", "phone", "created_at"),
    )
    
    def __repr__(self):
        return f"<SmsCode(id={self.id}, phone={self.phone})>"
