import asyncio
from decimal import Decimal
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker
from starlette.requests import Request

from app.database import Base
from app.models.membership_entitlement import MembershipEntitlement
from app.models.user import User


_payment_path = Path(__file__).resolve().parents[2] / "app/api/routes/payment.py"
_payment_spec = spec_from_file_location("jobpal_payment_admin_route_under_test", _payment_path)
_payment_module = module_from_spec(_payment_spec)
assert _payment_spec is not None and _payment_spec.loader is not None
_payment_spec.loader.exec_module(_payment_module)

PaymentOrder = _payment_module.PaymentOrder
AdminGrantMembershipRequest = _payment_module.AdminGrantMembershipRequest
admin_grant_membership = _payment_module.admin_grant_membership


def _make_session():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    with engine.begin() as conn:
        conn.execute(text("DROP TABLE IF EXISTS payment_orders"))
        conn.execute(
            text(
                """
                CREATE TABLE payment_orders (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    order_no VARCHAR(64) UNIQUE NOT NULL,
                    user_id BIGINT NOT NULL,
                    product_id VARCHAR(128) NOT NULL,
                    product_name VARCHAR(128) NOT NULL,
                    original_product_id VARCHAR(128),
                    amount NUMERIC(10, 2) NOT NULL,
                    currency VARCHAR(8) DEFAULT 'CNY',
                    payment_method VARCHAR(32) NOT NULL,
                    status VARCHAR(32) DEFAULT 'pending',
                    transaction_id VARCHAR(128),
                    original_transaction_id VARCHAR(128),
                    subscription_start DATETIME,
                    subscription_end DATETIME,
                    environment VARCHAR(32),
                    platform VARCHAR(32),
                    raw_data TEXT,
                    created_at DATETIME,
                    updated_at DATETIME,
                    paid_at DATETIME,
                    expire_at DATETIME NOT NULL
                )
                """
            )
        )
    Session = sessionmaker(bind=engine)
    return Session()


def _make_admin_request():
    return Request(
        {
            "type": "http",
            "method": "POST",
            "path": "/api/payment/admin/grant-membership",
            "headers": [(b"x-admin-token", b"unit-test-only")],
            "client": ("127.0.0.1", 51888),
        }
    )


def test_admin_grant_membership_creates_zero_amount_order_and_entitlement(monkeypatch):
    monkeypatch.setattr(_payment_module.settings, "admin_api_token", "unit-test-only")
    db = _make_session()
    user = User(
        id=99,
        provider="phone",
        provider_user_id="13800000000",
        phone="13800000000",
        is_pro=False,
    )
    db.add(user)
    db.commit()

    payload = AdminGrantMembershipRequest(
        identifier="13800000000",
        product_id="yearly",
        operator="dashboard-test",
        remark="unit test grant",
    )

    response = asyncio.run(admin_grant_membership(payload=payload, req=_make_admin_request(), db=db))

    order = db.query(PaymentOrder).filter(PaymentOrder.user_id == user.id).one()
    entitlement = db.query(MembershipEntitlement).filter(MembershipEntitlement.user_id == user.id).one()
    refreshed_user = db.query(User).filter(User.id == user.id).one()

    assert response.success is True
    assert response.payment_method == "admin_zero"
    assert response.amount == "0.00"
    assert order.amount == Decimal("0.00")
    assert order.payment_method == "admin_zero"
    assert order.status == "paid"
    assert order.platform == "admin_dashboard"
    assert order.expire_at is not None
    assert entitlement.source == "admin_zero"
    assert entitlement.source_ref_id == order.order_no
    assert refreshed_user.is_pro is True
    assert refreshed_user.pro_type == "yearly"
