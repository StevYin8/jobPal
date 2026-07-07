from datetime import datetime, timedelta
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import pytest
from fastapi import HTTPException
from starlette.requests import Request
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.database import Base
from app.models.user import User
from app.models.redeem_code import RedeemCode, RedeemCodeRedemption
from app.models.membership_entitlement import MembershipEntitlement

_redeem_path = Path(__file__).resolve().parents[2] / "app/api/routes/redeem_code.py"
_redeem_spec = spec_from_file_location("jobpal_redeem_route_under_test", _redeem_path)
_redeem_module = module_from_spec(_redeem_spec)
assert _redeem_spec is not None and _redeem_spec.loader is not None
_redeem_spec.loader.exec_module(_redeem_module)

redeem_code = _redeem_module.redeem_code
RedeemCodeRequest = _redeem_module.RedeemCodeRequest
CreateRedeemCodesRequest = _redeem_module.CreateRedeemCodesRequest
RevokeRedeemCodeRequest = _redeem_module.RevokeRedeemCodeRequest
create_redeem_codes = _redeem_module.generate_redeem_codes
list_redeem_codes = _redeem_module.list_redeem_codes
list_redemptions = _redeem_module.list_redemptions
revoke_redeem_code = _redeem_module.revoke_redeem_code


class _FakeClient:
    host = "127.0.0.1"


class _FakeRequest:
    def __init__(self, authorization: str = "", admin_token: str = ""):
        self.client = _FakeClient()
        self.headers = {}
        if authorization:
            self.headers["Authorization"] = authorization
        if admin_token:
            self.headers["X-Admin-Token"] = admin_token


def _make_session():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    Base.metadata.create_all(bind=engine)
    Session = sessionmaker(bind=engine)
    return Session()


def _seed_user(db, user_id: int = 1, *, is_pro: bool = False, pro_type: str = None, pro_expire_at=None):
    user = User(
        id=user_id,
        provider="phone",
        provider_user_id=f"phone-{user_id}",
        is_pro=is_pro,
        pro_type=pro_type,
        pro_expire_at=pro_expire_at,
    )
    db.add(user)
    db.commit()
    return user


def _seed_code(
    db,
    *,
    code_text: str = "JP8X2KQ9L1",
    reward_type: str = "yearly",
    status: str = "unused",
    assigned_user_id=None,
    expires_at=None,
    batch_no: str = "BATCH-001",
):
    code = RedeemCode(
        code_text=code_text,
        reward_type=reward_type,
        status=status,
        assigned_user_id=assigned_user_id,
        expires_at=expires_at,
        batch_no=batch_no,
        created_at=datetime.utcnow(),
        updated_at=datetime.utcnow(),
    )
    db.add(code)
    db.commit()
    return code


@pytest.fixture(autouse=True)
def _patch_auth_and_admin(monkeypatch):
    monkeypatch.setattr(_redeem_module.settings, "admin_api_token", "admin-secret")

    def fake_get_current_user_from_token(authorization, db):
        token = authorization.replace("Bearer ", "")
        user_id = int(token.split("-")[-1])
        user = db.query(User).filter(User.id == user_id).first()
        assert user is not None
        return user

    monkeypatch.setattr(_redeem_module, "get_current_user_from_token", fake_get_current_user_from_token)


def test_redeem_code_success_updates_membership_and_log():
    db = _make_session()
    _seed_user(db, user_id=1)
    _seed_code(db, code_text="JP8X2KQ9L1", reward_type="yearly")

    response = __import__("asyncio").run(
        redeem_code(
            payload=RedeemCodeRequest(code="jp8x2kq9l1", platform="ios", device_id="dev-1", idempotency_key="idem-1"),
            req=_FakeRequest(authorization="Bearer token-1"),
            db=db,
        )
    )

    user = db.query(User).filter(User.id == 1).first()
    code = db.query(RedeemCode).filter(RedeemCode.code_text == "JP8X2KQ9L1").first()
    logs = db.query(RedeemCodeRedemption).all()
    entitlements = db.query(MembershipEntitlement).filter(MembershipEntitlement.user_id == 1).all()

    assert response.success is True
    assert response.reward_type == "yearly"
    assert user.is_pro is True
    assert user.pro_type == "yearly"
    assert user.pro_expire_at is not None
    assert len(entitlements) == 1
    assert entitlements[0].kind == "bonus"
    assert code.status == "redeemed"
    assert code.redeemed_by_user_id == 1
    assert len(logs) == 1
    assert logs[0].result_status == "success"


def test_redeem_weekly_code_updates_membership_and_entitlement_duration():
    db = _make_session()
    _seed_user(db, user_id=2)
    _seed_code(db, code_text="JPWEEK0001", reward_type="weekly", batch_no="BATCH-WEEK-001")

    response = __import__("asyncio").run(
        redeem_code(
            payload=RedeemCodeRequest(code="JPWEEK0001", platform="web", device_id="dev-week", idempotency_key="idem-week"),
            req=_FakeRequest(authorization="Bearer token-2"),
            db=db,
        )
    )

    user = db.query(User).filter(User.id == 2).first()
    entitlement = db.query(MembershipEntitlement).filter(MembershipEntitlement.user_id == 2).one()
    code = db.query(RedeemCode).filter(RedeemCode.code_text == "JPWEEK0001").first()

    assert response.success is True
    assert response.reward_type == "weekly"
    assert user.is_pro is True
    assert user.pro_type == "weekly"
    assert entitlement.product_id == "weekly"
    assert entitlement.duration_days == 7
    assert entitlement.kind == "bonus"
    assert code.status == "redeemed"


def test_redeem_code_on_top_of_active_subscription_extends_effective_expiry():
    db = _make_session()
    subscription_end = datetime.utcnow() + timedelta(days=90)
    _seed_user(db, user_id=3, is_pro=True, pro_type="quarterly", pro_expire_at=subscription_end)
    _seed_code(db, code_text="JPBONUS003", reward_type="monthly")

    payment_module = _redeem_module.update_user_pro_status.__globals__
    sync_subscription_entitlement = payment_module["sync_subscription_entitlement"]
    recompute_user_membership = payment_module["recompute_user_membership"]

    user = db.query(User).filter(User.id == 3).first()
    sync_subscription_entitlement(
        db,
        user=user,
        source="apple",
        product_id="quarterly",
        start_at=datetime.utcnow(),
        end_at=subscription_end,
        source_ref_type="transaction_id",
        source_ref_id="tx-seeded-sub-3",
        external_transaction_id="tx-seeded-sub-3",
        meta={"seed": True},
    )
    recompute_user_membership(db, user)
    db.commit()

    response = __import__("asyncio").run(
        redeem_code(
            payload=RedeemCodeRequest(code="JPBONUS003", platform="ios", device_id="dev-3", idempotency_key="idem-3"),
            req=_FakeRequest(authorization="Bearer token-3"),
            db=db,
        )
    )

    db.refresh(user)
    assert response.success is True
    assert user.pro_type == "quarterly"
    assert user.pro_expire_at is not None
    assert abs((user.pro_expire_at - (subscription_end + timedelta(days=30))).total_seconds()) < 5



def test_redeem_code_lifetime_user_cannot_redeem_term_code():
    db = _make_session()
    _seed_user(
        db,
        user_id=1,
        is_pro=True,
        pro_type="lifetime",
        pro_expire_at=datetime(9999, 12, 31, 23, 59, 59),
    )
    _seed_code(db, code_text="JPMONTH001", reward_type="monthly")

    with pytest.raises(HTTPException) as exc:
        __import__("asyncio").run(
            redeem_code(
                payload=RedeemCodeRequest(code="JPMONTH001", platform="ios", device_id="dev-1", idempotency_key="idem-3"),
                req=_FakeRequest(authorization="Bearer token-1"),
                db=db,
            )
        )

    assert exc.value.status_code == 400
    assert exc.value.detail == "当前账号已是终身会员，无需重复兑换"
    log = db.query(RedeemCodeRedemption).order_by(RedeemCodeRedemption.id.desc()).first()
    assert log.result_status == "rejected"


def test_admin_generate_redeem_codes_with_quantity():
    db = _make_session()

    response = __import__("asyncio").run(
        create_redeem_codes(
            payload=CreateRedeemCodesRequest(reward_type="yearly", quantity=3, batch_no="BATCH-QTY-001", channel="kol"),
            req=_FakeRequest(admin_token="admin-secret"),
            db=db,
        )
    )

    rows = db.query(RedeemCode).order_by(RedeemCode.id.asc()).all()

    assert response.success is True
    assert response.quantity == 3
    assert response.batch_no == "BATCH-QTY-001"
    assert len(response.codes) == 3
    assert len(rows) == 3
    assert all(row.code_text.startswith("JP") for row in rows)
    assert len({row.code_text for row in rows}) == 3


def test_admin_generate_weekly_redeem_codes_with_paid_channel():
    db = _make_session()

    response = __import__("asyncio").run(
        create_redeem_codes(
            payload=CreateRedeemCodesRequest(reward_type="weekly", quantity=2, batch_no="BATCH-WEEK-ADMIN", channel="xianyu"),
            req=_FakeRequest(admin_token="admin-secret"),
            db=db,
        )
    )

    rows = db.query(RedeemCode).order_by(RedeemCode.id.asc()).all()

    assert response.success is True
    assert response.reward_type == "weekly"
    assert response.quantity == 2
    assert all(row.reward_type == "weekly" for row in rows)
    assert all(row.channel == "xianyu" for row in rows)


def test_admin_list_redeem_codes_and_redemptions():
    db = _make_session()
    _seed_user(db, user_id=1)
    code = _seed_code(db, code_text="JPQUERY001", reward_type="quarterly", batch_no="BATCH-LIST-001")
    db.add(
        RedeemCodeRedemption(
            redeem_code_id=code.id,
            user_id=1,
            input_code_text="JPQUERY001",
            reward_type="quarterly",
            result_status="success",
            membership_after_type="quarterly",
            membership_after_expire_at=datetime.utcnow() + timedelta(days=90),
            platform="ios",
            created_at=datetime.utcnow(),
        )
    )
    db.commit()

    code_list = __import__("asyncio").run(
        list_redeem_codes(
            req=_FakeRequest(admin_token="admin-secret"),
            batch_no="BATCH-LIST-001",
            status=None,
            reward_type=None,
            channel=None,
            keyword=None,
            page=1,
            page_size=20,
            db=db,
        )
    )
    redemption_list = __import__("asyncio").run(
        list_redemptions(
            req=_FakeRequest(admin_token="admin-secret"),
            batch_no="BATCH-LIST-001",
            user_id=1,
            code_text="JPQUERY001",
            result_status="success",
            start_time=None,
            end_time=None,
            page=1,
            page_size=20,
            db=db,
        )
    )

    assert code_list.success is True
    assert code_list.total == 1
    assert code_list.items[0].code_text == "JPQUERY001"
    assert redemption_list.success is True
    assert redemption_list.total == 1
    assert redemption_list.items[0].code_text == "JPQUERY001"
    assert redemption_list.items[0].result_status == "success"


def test_admin_revoke_unused_code():
    db = _make_session()
    _seed_code(db, code_text="JPREVOKE01", reward_type="yearly", status="unused")

    response = __import__("asyncio").run(
        revoke_redeem_code(
            payload=RevokeRedeemCodeRequest(code_text="JPREVOKE01", reason="测试码失效"),
            req=_FakeRequest(admin_token="admin-secret"),
            db=db,
        )
    )

    row = db.query(RedeemCode).filter(RedeemCode.code_text == "JPREVOKE01").first()
    assert response.success is True
    assert row.status == "revoked"
    assert "测试码失效" in (row.meta_json or "")
