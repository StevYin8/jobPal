from datetime import datetime, timedelta
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker
from starlette.requests import Request

from app.database import Base
from app.models.user import User

_payment_path = Path(__file__).resolve().parents[2] / "app/api/routes/payment.py"
_payment_spec = spec_from_file_location("jobpal_payment_route_under_test", _payment_path)
_payment_module = module_from_spec(_payment_spec)
assert _payment_spec is not None and _payment_spec.loader is not None
_payment_spec.loader.exec_module(_payment_module)

PaymentOrder = _payment_module.PaymentOrder
ApplePurchaseSyncRequest = _payment_module.ApplePurchaseSyncRequest
sync_apple_purchase = _payment_module.sync_apple_purchase


def _make_session():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    with engine.begin() as conn:
        conn.execute(text("DROP TABLE IF EXISTS payment_orders"))
        conn.execute(text("""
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
                expire_at DATETIME
            )
        """))
    Session = sessionmaker(bind=engine)
    return Session()


def _make_request():
    return Request({"type": "http", "headers": []})


def _seed_user(db, user_id: int = 1):
    user = User(
        id=user_id,
        provider="apple",
        provider_user_id=f"apple-user-{user_id}",
        is_pro=False,
    )
    db.add(user)
    db.commit()
    return user


def _auth_header(user_id: int = 1):
    return f"Bearer test-token-{user_id}"


def _patch_auth(monkeypatch, user_id: int = 1):
    def fake_get_current_user_from_token(authorization, db):
        assert authorization == _auth_header(user_id)
        user = db.query(User).filter(User.id == user_id).first()
        assert user is not None
        return user

    monkeypatch.setattr(
        _payment_module,
        "get_current_user_from_token",
        fake_get_current_user_from_token,
    )


def test_apple_sync_purchase_creates_orders_for_all_memberships(monkeypatch):
    db = _make_session()
    _seed_user(db, user_id=1)
    _patch_auth(monkeypatch, user_id=1)

    now = datetime.utcnow()
    request = ApplePurchaseSyncRequest(
        transactions=[
            {
                "transaction_id": "tx-monthly-1",
                "original_transaction_id": "otx-monthly-1",
                "product_id": "com.jobpal.monthly.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "expires_date": int((now + timedelta(days=30)).timestamp() * 1000),
                "environment": "Production",
            },
            {
                "transaction_id": "tx-quarterly-1",
                "original_transaction_id": "otx-quarterly-1",
                "product_id": "com.jobpal.quarterly.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "expires_date": int((now + timedelta(days=90)).timestamp() * 1000),
                "environment": "Production",
            },
            {
                "transaction_id": "tx-yearly-1",
                "original_transaction_id": "otx-yearly-1",
                "product_id": "com.jobpal.yearly.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "expires_date": int((now + timedelta(days=365)).timestamp() * 1000),
                "environment": "Production",
            },
            {
                "transaction_id": "tx-lifetime-1",
                "original_transaction_id": "otx-lifetime-1",
                "product_id": "com.jobpal.lifetime.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "environment": "Production",
            },
        ]
    )

    response = __import__("asyncio").run(
        sync_apple_purchase(
            request=request,
            req=_make_request(),
            authorization=_auth_header(1),
            db=db,
        )
    )

    orders = db.query(PaymentOrder).filter(PaymentOrder.user_id == 1).all()
    product_ids = {order.product_id for order in orders}

    assert response.success is True
    assert response.synced_transactions == 4
    assert product_ids == {"monthly", "quarterly", "yearly", "lifetime"}

    user = db.query(User).filter(User.id == 1).first()
    assert user is not None
    assert user.is_pro is True
    assert user.pro_type == "lifetime"


def test_apple_sync_purchase_duplicate_transaction_is_idempotent(monkeypatch):
    db = _make_session()
    _seed_user(db, user_id=2)
    _patch_auth(monkeypatch, user_id=2)

    now = datetime.utcnow()
    request = ApplePurchaseSyncRequest(
        transactions=[
            {
                "transaction_id": "tx-quarterly-dup",
                "original_transaction_id": "otx-quarterly-dup",
                "product_id": "com.jobpal.quarterly.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "expires_date": int((now + timedelta(days=90)).timestamp() * 1000),
                "environment": "Production",
            }
        ]
    )

    first = __import__("asyncio").run(
        sync_apple_purchase(
            request=request,
            req=_make_request(),
            authorization=_auth_header(2),
            db=db,
        )
    )
    second = __import__("asyncio").run(
        sync_apple_purchase(
            request=request,
            req=_make_request(),
            authorization=_auth_header(2),
            db=db,
        )
    )

    orders = db.query(PaymentOrder).filter(PaymentOrder.user_id == 2).all()
    assert len(orders) == 1
    assert first.synced_transactions == 1
    assert second.synced_transactions == 0
    assert second.message == "交易已同步"


def test_apple_sync_purchase_unknown_product_does_not_create_order(monkeypatch):
    db = _make_session()
    _seed_user(db, user_id=3)
    _patch_auth(monkeypatch, user_id=3)

    now = datetime.utcnow()
    request = ApplePurchaseSyncRequest(
        transactions=[
            {
                "transaction_id": "tx-unknown-1",
                "original_transaction_id": "otx-unknown-1",
                "product_id": "com.jobpal.unknown.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "environment": "Production",
            }
        ]
    )

    response = __import__("asyncio").run(
        sync_apple_purchase(
            request=request,
            req=_make_request(),
            authorization=_auth_header(3),
            db=db,
        )
    )

    orders = db.query(PaymentOrder).filter(PaymentOrder.user_id == 3).all()
    user = db.query(User).filter(User.id == 3).first()

    assert response.success is True
    assert response.synced_transactions == 0
    assert response.message == "同步失败：存在未知商品ID"
    assert orders == []
    assert user is not None
    assert user.is_pro is False
