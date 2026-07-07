from datetime import datetime, timedelta

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.database import Base
from app.models.membership_entitlement import MembershipEntitlement
from app.models.user import User
from scripts.local.scraper_dashboard import (
    _dashboard_subscription_summary,
    _dashboard_user_membership_payload,
)


def _make_session():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    Session = sessionmaker(bind=engine)
    return Session()


def test_dashboard_free_summary_does_not_fallback_to_old_entitlement():
    db = _make_session()
    user = User(
        id=191,
        provider="phone",
        provider_user_id="19821191299",
        phone="19821191299",
        is_pro=False,
        pro_type="weekly",
        pro_expire_at=datetime.utcnow() + timedelta(days=7),
    )
    db.add(user)
    db.add(
        MembershipEntitlement(
            user_id=191,
            source="redeem",
            kind="bonus",
            product_id="weekly",
            status="revoked",
            start_at=datetime(2026, 7, 7, 1, 44, 19),
            end_at=datetime(2026, 7, 14, 1, 44, 19),
            source_ref_type="redeem_code",
            source_ref_id="11",
        )
    )
    db.commit()

    summary = _dashboard_subscription_summary(db, user)

    assert summary["source"] == "free"
    assert summary["source_label"] == "-"
    assert summary["plan_label"] == "Free"
    assert summary["expire_at"] is None
    assert summary["expire_text"] == "-"


def test_dashboard_revoked_entitlement_renders_start_and_end_events():
    db = _make_session()
    user = User(
        id=192,
        provider="phone",
        provider_user_id="19821191299",
        phone="19821191299",
        is_pro=False,
    )
    db.add(user)
    db.add(
        MembershipEntitlement(
            user_id=192,
            source="redeem",
            kind="bonus",
            product_id="weekly",
            status="revoked",
            start_at=datetime(2026, 7, 7, 1, 44, 19),
            end_at=datetime(2026, 7, 14, 1, 44, 19),
            source_ref_type="redeem_code",
            source_ref_id="11",
            meta_json='{"revoked_at":"2026-07-08T09:30:00"}',
            created_at=datetime(2026, 7, 7, 1, 44, 19),
            updated_at=datetime(2026, 7, 8, 9, 30, 0),
        )
    )
    db.commit()

    payload = _dashboard_user_membership_payload(db, user, include_orders=True)

    assert [item["status_label"] for item in payload["entitlements"]] == ["移出", "开始"]
    assert payload["entitlements"][0]["start_at"] is None
    assert payload["entitlements"][0]["end_at"] == "2026-07-08T09:30:00"
    assert payload["entitlements"][1]["start_at"] == "2026-07-07T01:44:19"
    assert payload["entitlements"][1]["end_at"] is None
