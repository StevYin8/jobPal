from datetime import datetime

from sqlalchemy import BigInteger, Column, DateTime, Index, Integer, String, Text

from app.database import Base


SQLITE_PK_BIGINT = BigInteger().with_variant(Integer, "sqlite")


class MembershipEntitlement(Base):
    """Membership entitlement ledger for subscriptions, bonuses, and lifetime grants."""

    __tablename__ = "membership_entitlements"

    id = Column(SQLITE_PK_BIGINT, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, nullable=False, index=True)
    source = Column(String(32), nullable=False, index=True)  # apple | huawei | redeem | manual
    kind = Column(String(32), nullable=False, index=True)  # subscription | bonus | lifetime
    product_id = Column(String(32), nullable=True)
    status = Column(String(32), nullable=False, default="active", index=True)

    start_at = Column(DateTime, nullable=True, index=True)
    end_at = Column(DateTime, nullable=True, index=True)
    duration_days = Column(Integer, nullable=True)

    source_ref_type = Column(String(64), nullable=True)
    source_ref_id = Column(String(128), nullable=True, index=True)
    external_transaction_id = Column(String(128), nullable=True, index=True)
    original_transaction_id = Column(String(128), nullable=True, index=True)

    meta_json = Column(Text, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_membership_entitlements_user_status", "user_id", "status"),
        Index("idx_membership_entitlements_source_tx", "source", "external_transaction_id"),
        Index("idx_membership_entitlements_user_kind", "user_id", "kind"),
    )
