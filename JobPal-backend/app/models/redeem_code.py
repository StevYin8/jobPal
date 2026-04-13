from datetime import datetime

from sqlalchemy import BigInteger, Column, DateTime, Index, Integer, String, Text

from app.database import Base


SQLITE_PK_BIGINT = BigInteger().with_variant(Integer, "sqlite")


class RedeemCode(Base):
    __tablename__ = "redeem_codes"

    id = Column(SQLITE_PK_BIGINT, primary_key=True, autoincrement=True)
    code_text = Column(String(64), unique=True, nullable=False, index=True)
    reward_type = Column(String(32), nullable=False)
    status = Column(String(32), nullable=False, default="unused", index=True)
    batch_no = Column(String(64), nullable=True, index=True)
    channel = Column(String(64), nullable=True)
    assigned_user_id = Column(BigInteger, nullable=True, index=True)
    redeemed_by_user_id = Column(BigInteger, nullable=True, index=True)
    redeemed_at = Column(DateTime, nullable=True)
    expires_at = Column(DateTime, nullable=True, index=True)
    remark = Column(Text, nullable=True)
    meta_json = Column(Text, nullable=True)
    created_by = Column(String(64), nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_redeem_codes_batch_status", "batch_no", "status"),
    )


class RedeemCodeRedemption(Base):
    __tablename__ = "redeem_code_redemptions"

    id = Column(SQLITE_PK_BIGINT, primary_key=True, autoincrement=True)
    redeem_code_id = Column(BigInteger, nullable=True, index=True)
    user_id = Column(BigInteger, nullable=False, index=True)
    input_code_text = Column(String(64), nullable=False, index=True)
    reward_type = Column(String(32), nullable=True)
    membership_before_type = Column(String(32), nullable=True)
    membership_before_expire_at = Column(DateTime, nullable=True)
    membership_after_type = Column(String(32), nullable=True)
    membership_after_expire_at = Column(DateTime, nullable=True)
    device_id = Column(String(128), nullable=True, index=True)
    ip_address = Column(String(64), nullable=True, index=True)
    platform = Column(String(32), nullable=True)
    idempotency_key = Column(String(128), nullable=True, index=True)
    result_status = Column(String(32), nullable=False, index=True)
    failure_reason = Column(String(255), nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)

    __table_args__ = (
        Index("idx_redeem_redemptions_user_code", "user_id", "input_code_text"),
        Index("idx_redeem_redemptions_idempotency", "user_id", "input_code_text", "idempotency_key"),
    )
