#!/usr/bin/env python3
"""Backfill membership entitlements from historical payment / redeem / user data.

Usage:
  python3 scripts/backfill_membership_entitlements.py --dry-run
  python3 scripts/backfill_membership_entitlements.py --apply
"""
import argparse
import json
import os
import sys
from datetime import datetime, timedelta
from typing import Optional

CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(CURRENT_DIR)
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from sqlalchemy.orm import Session

from app.database import SessionLocal
from app.models.user import User
from app.models.payment_order import PaymentOrder
from app.models.redeem_code import RedeemCode, RedeemCodeRedemption
from app.models.membership_entitlement import MembershipEntitlement
from app.api.routes.payment import (
    APPLE_PRODUCT_MAP,
    HUAWEI_PRODUCT_MAP,
    LIFETIME_EXPIRE_AT,
    PRODUCTS,
    recompute_user_membership,
    sync_subscription_entitlement,
)


def normalize_product_id(product_id: Optional[str], original_product_id: Optional[str] = None) -> Optional[str]:
    if product_id in PRODUCTS:
        return product_id
    if original_product_id in APPLE_PRODUCT_MAP:
        return APPLE_PRODUCT_MAP[original_product_id]
    if original_product_id in HUAWEI_PRODUCT_MAP:
        return HUAWEI_PRODUCT_MAP[original_product_id]
    if product_id in APPLE_PRODUCT_MAP:
        return APPLE_PRODUCT_MAP[product_id]
    if product_id in HUAWEI_PRODUCT_MAP:
        return HUAWEI_PRODUCT_MAP[product_id]
    return None


def entitlement_exists(db: Session, **filters) -> bool:
    query = db.query(MembershipEntitlement)
    for key, value in filters.items():
        query = query.filter(getattr(MembershipEntitlement, key) == value)
    return query.first() is not None


def backfill_payment_orders(db: Session) -> int:
    created = 0
    orders = db.query(PaymentOrder).filter(PaymentOrder.status == 'paid').order_by(PaymentOrder.id.asc()).all()
    users = {user.id: user for user in db.query(User).all()}

    for order in orders:
        user = users.get(order.user_id)
        if user is None:
            continue

        normalized_product = normalize_product_id(order.product_id, order.original_product_id)
        if normalized_product is None:
            continue

        source = order.payment_method or 'manual'
        source_ref_type = 'transaction_id' if order.transaction_id else 'order_no'
        source_ref_id = order.transaction_id or order.order_no
        external_transaction_id = order.transaction_id

        if external_transaction_id and entitlement_exists(
            db,
            user_id=user.id,
            source=source,
            kind='lifetime' if normalized_product == 'lifetime' else 'subscription',
            external_transaction_id=external_transaction_id,
        ):
            continue

        if not external_transaction_id and entitlement_exists(
            db,
            user_id=user.id,
            source=source,
            kind='lifetime' if normalized_product == 'lifetime' else 'subscription',
            source_ref_type=source_ref_type,
            source_ref_id=source_ref_id,
        ):
            continue

        start_at = order.subscription_start or order.paid_at or order.created_at or datetime.utcnow()
        if normalized_product == 'lifetime':
            end_at = None
        else:
            end_at = order.subscription_end
            if end_at is None:
                duration_days = PRODUCTS[normalized_product]['duration_days']
                end_at = start_at + timedelta(days=duration_days)

        raw_meta = None
        if order.raw_data:
            try:
                raw_meta = json.loads(order.raw_data)
            except Exception:
                raw_meta = {'raw_data': order.raw_data}

        sync_subscription_entitlement(
            db,
            user=user,
            source=source,
            product_id=normalized_product,
            start_at=start_at,
            end_at=end_at,
            source_ref_type=source_ref_type,
            source_ref_id=source_ref_id,
            external_transaction_id=external_transaction_id,
            original_transaction_id=order.original_transaction_id,
            meta={
                'backfill_from': 'payment_orders',
                'order_no': order.order_no,
                'payment_method': order.payment_method,
                'raw': raw_meta,
            },
        )
        created += 1

    return created


def backfill_redeem_bonus(db: Session) -> int:
    created = 0
    rows = (
        db.query(RedeemCode, RedeemCodeRedemption)
        .join(RedeemCodeRedemption, RedeemCodeRedemption.redeem_code_id == RedeemCode.id)
        .filter(RedeemCodeRedemption.result_status == 'success')
        .order_by(RedeemCodeRedemption.id.asc())
        .all()
    )
    users = {user.id: user for user in db.query(User).all()}

    for code, redemption in rows:
        user = users.get(redemption.user_id)
        if user is None:
            continue
        reward_type = normalize_product_id(code.reward_type)
        if reward_type is None:
            continue

        if reward_type == 'lifetime':
            kind = 'lifetime'
        else:
            kind = 'bonus'

        if entitlement_exists(
            db,
            user_id=user.id,
            source='redeem',
            kind=kind,
            source_ref_type='redeem_code',
            source_ref_id=str(code.id),
        ):
            continue

        granted_at = redemption.created_at or code.redeemed_at or code.updated_at or datetime.utcnow()
        duration_days = None if reward_type == 'lifetime' else PRODUCTS[reward_type]['duration_days']
        end_at = LIFETIME_EXPIRE_AT if reward_type == 'lifetime' else granted_at + timedelta(days=duration_days)

        db.add(MembershipEntitlement(
            user_id=user.id,
            source='redeem',
            kind=kind,
            product_id=reward_type,
            status='active',
            start_at=granted_at,
            end_at=end_at,
            duration_days=duration_days,
            source_ref_type='redeem_code',
            source_ref_id=str(code.id),
            meta_json=json.dumps({
                'backfill_from': 'redeem_code_redemptions',
                'code_text': code.code_text,
                'reward_type': code.reward_type,
                'redemption_id': redemption.id,
            }, ensure_ascii=False),
        ))
        created += 1

    return created


def backfill_user_fallback(db: Session) -> int:
    created = 0
    users = db.query(User).all()

    for user in users:
        has_any = db.query(MembershipEntitlement).filter(MembershipEntitlement.user_id == user.id).first() is not None
        if has_any:
            continue
        if not user.is_pro and not user.pro_type and not user.pro_expire_at:
            continue

        product_id = normalize_product_id(user.pro_type) or user.pro_type
        if product_id not in PRODUCTS:
            continue

        if product_id == 'lifetime' or (user.pro_expire_at and user.pro_expire_at >= datetime(9000, 1, 1)):
            db.add(MembershipEntitlement(
                user_id=user.id,
                source='manual',
                kind='lifetime',
                product_id='lifetime',
                status='active',
                start_at=user.created_at or datetime.utcnow(),
                end_at=LIFETIME_EXPIRE_AT,
                duration_days=None,
                source_ref_type='user_snapshot',
                source_ref_id=str(user.id),
                meta_json=json.dumps({'backfill_from': 'users.pro_fields'}, ensure_ascii=False),
            ))
            created += 1
            continue

        duration_days = PRODUCTS[product_id]['duration_days']
        inferred_end = user.pro_expire_at or ((user.updated_at or user.created_at or datetime.utcnow()) + timedelta(days=duration_days))
        inferred_start = inferred_end - timedelta(days=duration_days)
        status = 'active' if inferred_end > datetime.utcnow() else 'expired'

        db.add(MembershipEntitlement(
            user_id=user.id,
            source='manual',
            kind='subscription',
            product_id=product_id,
            status=status,
            start_at=inferred_start,
            end_at=inferred_end,
            duration_days=duration_days,
            source_ref_type='user_snapshot',
            source_ref_id=str(user.id),
            meta_json=json.dumps({'backfill_from': 'users.pro_fields'}, ensure_ascii=False),
        ))
        created += 1

    return created


def recompute_all_users(db: Session) -> int:
    count = 0
    for user in db.query(User).all():
        recompute_user_membership(db, user)
        count += 1
    return count


def main():
    parser = argparse.ArgumentParser(description='Backfill membership entitlements from legacy data')
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--dry-run', action='store_true')
    mode.add_argument('--apply', action='store_true')
    args = parser.parse_args()

    db = SessionLocal()
    try:
        payment_created = backfill_payment_orders(db)
        redeem_created = backfill_redeem_bonus(db)
        fallback_created = backfill_user_fallback(db)
        recomputed_users = recompute_all_users(db)

        summary = {
            'payment_entitlements_created': payment_created,
            'redeem_entitlements_created': redeem_created,
            'fallback_entitlements_created': fallback_created,
            'users_recomputed': recomputed_users,
        }

        if args.dry_run:
            db.rollback()
            print(json.dumps({'mode': 'dry-run', **summary}, ensure_ascii=False, indent=2))
        else:
            db.commit()
            print(json.dumps({'mode': 'apply', **summary}, ensure_ascii=False, indent=2))
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


if __name__ == '__main__':
    main()
