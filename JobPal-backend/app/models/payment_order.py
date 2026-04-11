from datetime import datetime

from sqlalchemy import BigInteger, Column, DateTime, Numeric, String, Text

from app.database import Base


class PaymentOrder(Base):
    """
    Unified payment order record.

    Kept in app.models so repeated route-module imports in tests do not redeclare
    the SQLAlchemy table/index metadata.
    """

    __tablename__ = "payment_orders"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    order_no = Column(String(64), unique=True, nullable=False, index=True)
    user_id = Column(BigInteger, nullable=False, index=True)

    product_id = Column(String(128), nullable=False)
    product_name = Column(String(128), nullable=False)
    original_product_id = Column(String(128), nullable=True)

    amount = Column(Numeric(10, 2), nullable=False)
    currency = Column(String(8), default="CNY")

    payment_method = Column(String(32), nullable=False)
    status = Column(String(32), default="pending")
    transaction_id = Column(String(128), nullable=True, index=True)
    original_transaction_id = Column(String(128), nullable=True, index=True)

    subscription_start = Column(DateTime, nullable=True)
    subscription_end = Column(DateTime, nullable=True)

    environment = Column(String(32), nullable=True)
    platform = Column(String(32), nullable=True)
    raw_data = Column(Text, nullable=True)

    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    paid_at = Column(DateTime, nullable=True)
    expire_at = Column(DateTime, nullable=True)
