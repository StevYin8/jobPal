from datetime import datetime, timedelta
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker
from starlette.requests import Request

from app.database import Base
from app.models.user import User
from app.models.membership_entitlement import MembershipEntitlement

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
    entitlements = db.query(MembershipEntitlement).filter(MembershipEntitlement.user_id == 1).all()
    product_ids = {order.product_id for order in orders}

    assert response.success is True
    assert response.synced_transactions == 4
    assert product_ids == {"monthly", "quarterly", "yearly", "lifetime"}
    assert len(entitlements) == 4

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


def test_apple_subscription_plus_redeem_bonus_extends_effective_expiry(monkeypatch):
    db = _make_session()
    _seed_user(db, user_id=4)
    _patch_auth(monkeypatch, user_id=4)

    now = datetime.utcnow()
    request = ApplePurchaseSyncRequest(
        transactions=[
            {
                "transaction_id": "tx-quarterly-bonus-1",
                "original_transaction_id": "otx-quarterly-bonus-1",
                "product_id": "com.jobpal.quarterly.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "expires_date": int((now + timedelta(days=90)).timestamp() * 1000),
                "environment": "Production",
            }
        ]
    )

    response = __import__("asyncio").run(
        sync_apple_purchase(
            request=request,
            req=_make_request(),
            authorization=_auth_header(4),
            db=db,
        )
    )

    grant_bonus_entitlement = _payment_module.grant_bonus_entitlement
    recompute_user_membership = _payment_module.recompute_user_membership
    user = db.query(User).filter(User.id == 4).first()
    grant_bonus_entitlement(
        db,
        user=user,
        reward_type="monthly",
        source="redeem",
        source_ref_type="redeem_code",
        source_ref_id="rc-1",
        granted_at=now,
        meta={"test": True},
    )
    recompute_user_membership(db, user, now)
    db.commit()
    db.refresh(user)

    assert response.success is True
    assert user.is_pro is True
    assert user.pro_type == "quarterly"
    assert user.pro_expire_at is not None
    expected_expire_at = datetime.utcfromtimestamp(int((now + timedelta(days=120)).timestamp() * 1000) / 1000)
    assert abs((user.pro_expire_at - expected_expire_at).total_seconds()) < 5


def test_recompute_preserves_legacy_manual_pro_without_entitlements():
    db = _make_session()
    now = datetime.utcnow()
    user = User(
        id=21,
        provider="huawei",
        provider_user_id="legacy-huawei-user",
        phone="19821191299",
        nickname="StevYin8",
        is_pro=True,
        pro_type="lifetime",
        pro_expire_at=datetime(9999, 12, 31),
    )
    db.add(user)
    db.commit()

    recompute_user_membership = _payment_module.recompute_user_membership
    recompute_user_membership(db, user, now)
    db.commit()
    db.refresh(user)

    assert user.is_pro is True
    assert user.pro_type == "lifetime"
    assert user.pro_expire_at == datetime(9999, 12, 31)


def test_recompute_expires_legacy_manual_pro_when_expire_at_passed():
    db = _make_session()
    now = datetime.utcnow()
    expired_at = now - timedelta(days=1)
    user = User(
        id=22,
        provider="huawei",
        provider_user_id="legacy-expired-user",
        phone="19821191300",
        is_pro=True,
        pro_type="yearly",
        pro_expire_at=expired_at,
    )
    db.add(user)
    db.commit()

    recompute_user_membership = _payment_module.recompute_user_membership
    recompute_user_membership(db, user, now)
    db.commit()
    db.refresh(user)

    assert user.is_pro is False
    assert user.pro_type == "yearly"
    assert user.pro_expire_at == expired_at


def test_apple_renewal_does_not_wipe_existing_bonus(monkeypatch):
    db = _make_session()
    _seed_user(db, user_id=5)
    _patch_auth(monkeypatch, user_id=5)

    now = datetime.utcnow()
    first_request = ApplePurchaseSyncRequest(
        transactions=[
            {
                "transaction_id": "tx-quarterly-renew-1",
                "original_transaction_id": "otx-quarterly-renew",
                "product_id": "com.jobpal.quarterly.pro",
                "purchase_date": int(now.timestamp() * 1000),
                "expires_date": int((now + timedelta(days=90)).timestamp() * 1000),
                "environment": "Production",
            }
        ]
    )
    __import__("asyncio").run(
        sync_apple_purchase(
            request=first_request,
            req=_make_request(),
            authorization=_auth_header(5),
            db=db,
        )
    )

    grant_bonus_entitlement = _payment_module.grant_bonus_entitlement
    recompute_user_membership = _payment_module.recompute_user_membership
    user = db.query(User).filter(User.id == 5).first()
    grant_bonus_entitlement(
        db,
        user=user,
        reward_type="monthly",
        source="redeem",
        source_ref_type="redeem_code",
        source_ref_id="rc-2",
        granted_at=now,
        meta={"test": True},
    )
    recompute_user_membership(db, user, now)
    db.commit()

    renewal_request = ApplePurchaseSyncRequest(
        transactions=[
            {
                "transaction_id": "tx-quarterly-renew-2",
                "original_transaction_id": "otx-quarterly-renew",
                "product_id": "com.jobpal.quarterly.pro",
                "purchase_date": int((now + timedelta(days=90)).timestamp() * 1000),
                "expires_date": int((now + timedelta(days=180)).timestamp() * 1000),
                "environment": "Production",
            }
        ]
    )
    __import__("asyncio").run(
        sync_apple_purchase(
            request=renewal_request,
            req=_make_request(),
            authorization=_auth_header(5),
            db=db,
        )
    )

    db.refresh(user)
    assert user.is_pro is True
    assert user.pro_type == "quarterly"
    assert user.pro_expire_at is not None
    expected_expire_at = datetime.utcfromtimestamp(int((now + timedelta(days=210)).timestamp() * 1000) / 1000)
    assert abs((user.pro_expire_at - expected_expire_at).total_seconds()) < 5
