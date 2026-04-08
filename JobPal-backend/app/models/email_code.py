"""
Email verification code model.
"""
from datetime import datetime
from sqlalchemy import Column, BigInteger, String, DateTime, Boolean, Index
from app.database import Base


class EmailCode(Base):
    """Email verification codes table."""
    __tablename__ = "email_codes"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    email = Column(String(128), nullable=False, index=True)
    code = Column(String(6), nullable=False)
    purpose = Column(String(32), nullable=False, default="bind_email")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    expires_at = Column(DateTime, nullable=False)
    used = Column(Boolean, default=False)
    ip_address = Column(String(64), nullable=True)

    __table_args__ = (
        Index("idx_email_codes_email_created", "email", "created_at"),
        Index("idx_email_codes_email_purpose_created", "email", "purpose", "created_at"),
    )

    def __repr__(self):
        return f"<EmailCode(id={self.id}, email={self.email}, purpose={self.purpose})>"
