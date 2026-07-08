"""
Payment routes for WeChat Pay, Alipay, and Apple App Store integration.

设计原则:
1. users.is_pro / pro_type / pro_expire_at 作为兼容字段保留
2. payment_orders 记录支付交易,membership_entitlements 记录可叠加权益
3. 统一通过权益账本重算用户实际 Pro 状态,避免 Apple / Redeem 相互覆盖
"""
import uuid
import hashlib
import time
import json
import httpx
from datetime import datetime, timedelta
from fastapi import APIRouter, Depends, HTTPException, Request, Header, Query
from sqlalchemy.orm import Session
from sqlalchemy import Integer
from pydantic import BaseModel, Field
from typing import Optional, List
from loguru import logger
from decimal import Decimal

from app.api.dependencies import get_db
from app.models.user import User
from app.models.payment_order import PaymentOrder
from app.models.membership_entitlement import MembershipEntitlement
from app.config import get_settings
from app.services.membership_policy import expire_user_membership_if_needed, serialize_membership

settings = get_settings()
router = APIRouter(prefix="/payment", tags=["Payment"])
PRODUCTS = {
    'monthly': {
        'id': 'monthly',
        'name': '月度会员',
        'price': Decimal('28.00'),
        'price_usd': Decimal('3.99'),  # iOS 价格
        'duration_days': 30
    },
    'quarterly': {
        'id': 'quarterly',
        'name': '季度会员',
        'price': Decimal('48.00'),
        'price_usd': Decimal('6.99'),
        'duration_days': 90
    },
    'yearly': {
        'id': 'yearly',
        'name': '年度会员',
        'price': Decimal('128.00'),
        'price_usd': Decimal('19.99'),
        'duration_days': 365
    },
    'lifetime': {
        'id': 'lifetime',
        'name': '终身会员',
        'price': Decimal('398.00'),
        'price_usd': Decimal('59.99'),
        'duration_days': 36500  # ~100 years
    }
}

# iOS App Store product ID 映射到内部产品ID
APPLE_PRODUCT_MAP = {
    'com.jobpal.monthly.pro': 'monthly',
    'com.jobpal.quarterly.pro': 'quarterly',
    'com.jobpal.yearly.pro': 'yearly',
    'com.jobpal.lifetime.pro': 'lifetime',
}

# 华为 IAP product ID 映射到内部产品ID
HUAWEI_PRODUCT_MAP = {
    # 当前鸿蒙商品ID(与 AGC 保持一致)
    'com.jobpal.monthly.pro': 'monthly',
    'com.jobpal.quarterly.pro': 'quarterly',
    'com.jobpal.yearly.pro': 'yearly',
    'com.jobpal.new.lifetime.pro': 'lifetime',
    # 兼容历史商品ID,避免老版本客户端同步失败
    'com.jobpal.lifetime.pro': 'lifetime',
    'jobpal_monthly': 'monthly',
    'jobpal_quarterly': 'quarterly',
    'jobpal_yearly': 'yearly',
    'jobpal_lifetime': 'lifetime',
}


# ===========================================
# 权益账本辅助函数
# ===========================================
LIFETIME_EXPIRE_AT = datetime(9999, 12, 31, 23, 59, 59)
TERM_PRODUCT_IDS = {"monthly", "quarterly", "yearly"}


def _safe_json_dumps(value) -> str:
    return json.dumps(value, ensure_ascii=False) if value is not None else "{}"


def _is_lifetime_product(product_id: Optional[str]) -> bool:
    return product_id == "lifetime"


def _create_or_update_entitlement(
    db: Session,
    *,
    user_id: int,
    source: str,
    kind: str,
    product_id: Optional[str],
    start_at: Optional[datetime],
    end_at: Optional[datetime],
    duration_days: Optional[int],
    source_ref_type: Optional[str],
    source_ref_id: Optional[str],
    external_transaction_id: Optional[str] = None,
    original_transaction_id: Optional[str] = None,
    status: str = "active",
    meta: Optional[dict] = None,
) -> MembershipEntitlement:
    query = db.query(MembershipEntitlement).filter(
        MembershipEntitlement.user_id == user_id,
        MembershipEntitlement.source == source,
        MembershipEntitlement.kind == kind,
    )

    if external_transaction_id:
        query = query.filter(MembershipEntitlement.external_transaction_id == external_transaction_id)
    elif source_ref_type and source_ref_id:
        query = query.filter(
            MembershipEntitlement.source_ref_type == source_ref_type,
            MembershipEntitlement.source_ref_id == source_ref_id,
        )
    else:
        query = query.filter(MembershipEntitlement.id == -1)

    entitlement = query.first()
    if entitlement is None:
        entitlement = MembershipEntitlement(
            user_id=user_id,
            source=source,
            kind=kind,
            product_id=product_id,
            start_at=start_at,
            end_at=end_at,
            duration_days=duration_days,
            source_ref_type=source_ref_type,
            source_ref_id=source_ref_id,
            external_transaction_id=external_transaction_id,
            original_transaction_id=original_transaction_id,
            status=status,
            meta_json=_safe_json_dumps(meta),
        )
        db.add(entitlement)
        return entitlement

    entitlement.product_id = product_id
    entitlement.start_at = start_at
    entitlement.end_at = end_at
    entitlement.duration_days = duration_days
    entitlement.source_ref_type = source_ref_type
    entitlement.source_ref_id = source_ref_id
    entitlement.external_transaction_id = external_transaction_id
    entitlement.original_transaction_id = original_transaction_id
    entitlement.status = status
    entitlement.meta_json = _safe_json_dumps(meta)
    entitlement.updated_at = datetime.utcnow()
    return entitlement


def grant_bonus_entitlement(
    db: Session,
    *,
    user: User,
    reward_type: str,
    source: str,
    source_ref_type: str,
    source_ref_id: str,
    granted_at: Optional[datetime] = None,
    meta: Optional[dict] = None,
) -> MembershipEntitlement:
    granted_time = granted_at or datetime.utcnow()
    if reward_type == "lifetime":
        return _create_or_update_entitlement(
            db,
            user_id=user.id,
            source=source,
            kind="lifetime",
            product_id="lifetime",
            start_at=granted_time,
            end_at=LIFETIME_EXPIRE_AT,
            duration_days=None,
            source_ref_type=source_ref_type,
            source_ref_id=source_ref_id,
            status="active",
            meta=meta,
        )

    product = PRODUCTS.get(reward_type)
    if not product:
        raise ValueError(f"Unknown reward type: {reward_type}")

    duration_days = product["duration_days"]
    return _create_or_update_entitlement(
        db,
        user_id=user.id,
        source=source,
        kind="bonus",
        product_id=reward_type,
        start_at=granted_time,
        end_at=granted_time + timedelta(days=duration_days),
        duration_days=duration_days,
        source_ref_type=source_ref_type,
        source_ref_id=source_ref_id,
        status="active",
        meta=meta,
    )


def sync_subscription_entitlement(
    db: Session,
    *,
    user: User,
    source: str,
    product_id: str,
    start_at: Optional[datetime],
    end_at: Optional[datetime],
    source_ref_type: str,
    source_ref_id: str,
    external_transaction_id: Optional[str] = None,
    original_transaction_id: Optional[str] = None,
    meta: Optional[dict] = None,
) -> MembershipEntitlement:
    kind = "lifetime" if _is_lifetime_product(product_id) else "subscription"
    final_end_at = LIFETIME_EXPIRE_AT if kind == "lifetime" else end_at
    duration_days = None if kind == "lifetime" else PRODUCTS.get(product_id, {}).get("duration_days")
    status = "active"
    if kind == "subscription" and final_end_at and final_end_at <= datetime.utcnow():
        status = "expired"

    return _create_or_update_entitlement(
        db,
        user_id=user.id,
        source=source,
        kind=kind,
        product_id=product_id,
        start_at=start_at,
        end_at=final_end_at,
        duration_days=duration_days,
        source_ref_type=source_ref_type,
        source_ref_id=source_ref_id,
        external_transaction_id=external_transaction_id,
        original_transaction_id=original_transaction_id,
        status=status,
        meta=meta,
    )


def recompute_user_membership(db: Session, user: User, now: Optional[datetime] = None):
    current_time = now or datetime.utcnow()
    legacy_manual_pro = bool(user.is_pro)
    legacy_pro_type = user.pro_type
    legacy_pro_expire_at = user.pro_expire_at
    entitlements = (
        db.query(MembershipEntitlement)
        .filter(MembershipEntitlement.user_id == user.id)
        .order_by(MembershipEntitlement.created_at.asc(), MembershipEntitlement.id.asc())
        .all()
    )

    subscription_candidates: list[MembershipEntitlement] = []
    bonus_entitlements: list[MembershipEntitlement] = []
    has_lifetime = False

    for entitlement in entitlements:
        if entitlement.status == "revoked":
            continue

        if entitlement.kind == "lifetime":
            has_lifetime = True
            if entitlement.status != "active":
                entitlement.status = "active"
                entitlement.updated_at = current_time
            continue

        if entitlement.kind == "subscription":
            if entitlement.end_at and entitlement.end_at <= current_time:
                if entitlement.status != "expired":
                    entitlement.status = "expired"
                    entitlement.updated_at = current_time
            else:
                if entitlement.status != "active":
                    entitlement.status = "active"
                    entitlement.updated_at = current_time
            subscription_candidates.append(entitlement)
            continue

        if entitlement.kind == "bonus":
            if entitlement.status != "active":
                entitlement.status = "active"
                entitlement.updated_at = current_time
            bonus_entitlements.append(entitlement)

    if has_lifetime:
        user.is_pro = True
        user.pro_type = "lifetime"
        user.pro_expire_at = LIFETIME_EXPIRE_AT
        user.updated_at = current_time
        return

    latest_subscription_end: Optional[datetime] = None
    latest_subscription_product: Optional[str] = None
    latest_subscription_start: Optional[datetime] = None

    for entitlement in subscription_candidates:
        if entitlement.end_at and (latest_subscription_end is None or entitlement.end_at > latest_subscription_end):
            latest_subscription_end = entitlement.end_at
            latest_subscription_product = entitlement.product_id
            latest_subscription_start = entitlement.start_at

    total_bonus_days = 0
    for entitlement in bonus_entitlements:
        if entitlement.duration_days:
            total_bonus_days += entitlement.duration_days
        elif entitlement.start_at and entitlement.end_at:
            seconds = max((entitlement.end_at - entitlement.start_at).total_seconds(), 0)
            total_bonus_days += int(seconds // 86400)

    effective_expire_at: Optional[datetime] = None

    if latest_subscription_end:
        effective_expire_at = latest_subscription_end + timedelta(days=total_bonus_days)
    elif bonus_entitlements:
        bonus_cursor: Optional[datetime] = None
        for entitlement in sorted(
            bonus_entitlements,
            key=lambda item: (item.start_at or item.created_at or current_time, item.id),
        ):
            bonus_days = entitlement.duration_days
            if bonus_days is None and entitlement.start_at and entitlement.end_at:
                seconds = max((entitlement.end_at - entitlement.start_at).total_seconds(), 0)
                bonus_days = int(seconds // 86400)
            bonus_days = bonus_days or 0
            anchor = entitlement.start_at or entitlement.created_at or current_time
            if bonus_cursor and bonus_cursor > anchor:
                anchor = bonus_cursor
            bonus_cursor = anchor + timedelta(days=bonus_days)
        effective_expire_at = bonus_cursor

    if legacy_manual_pro and (not effective_expire_at or effective_expire_at <= current_time):
        if expire_user_membership_if_needed(user, current_time):
            return
        user.is_pro = True
        user.pro_type = legacy_pro_type
        user.pro_expire_at = legacy_pro_expire_at
        return

    user.is_pro = bool(effective_expire_at and effective_expire_at > current_time)
    if latest_subscription_product:
        user.pro_type = latest_subscription_product
    elif bonus_entitlements:
        user.pro_type = bonus_entitlements[-1].product_id
    else:
        user.pro_type = None
    user.pro_expire_at = effective_expire_at
    user.updated_at = current_time


def update_user_pro_status(
    user: User,
    product_id: str,
    subscription_end: Optional[datetime] = None,
    *,
    db: Optional[Session] = None,
    source: str = "manual",
    source_ref_type: Optional[str] = None,
    source_ref_id: Optional[str] = None,
    start_at: Optional[datetime] = None,
    external_transaction_id: Optional[str] = None,
    original_transaction_id: Optional[str] = None,
    meta: Optional[dict] = None,
):
    """Compatibility wrapper: writes into entitlement ledger, then recomputes user state."""
    current_time = datetime.utcnow()

    if db is None:
        product = PRODUCTS.get(product_id)
        if not product:
            return
        user.pro_type = product_id
        if product_id == 'lifetime':
            user.is_pro = True
            user.pro_expire_at = LIFETIME_EXPIRE_AT
        elif subscription_end:
            user.pro_expire_at = subscription_end
            user.is_pro = subscription_end > current_time
        else:
            duration_days = product['duration_days']
            current_expire = user.pro_expire_at
            if current_expire and current_expire > current_time and current_expire < datetime(9000, 1, 1):
                user.pro_expire_at = current_expire + timedelta(days=duration_days)
            else:
                user.pro_expire_at = current_time + timedelta(days=duration_days)
            user.is_pro = True
        user.updated_at = current_time
        return

    ref_type = source_ref_type or ("transaction" if external_transaction_id else "manual")
    ref_id = source_ref_id or external_transaction_id or f"{source}-{user.id}-{product_id}"

    if source == "redeem" and product_id != "lifetime":
        grant_bonus_entitlement(
            db,
            user=user,
            reward_type=product_id,
            source=source,
            source_ref_type=ref_type,
            source_ref_id=ref_id,
            granted_at=start_at or current_time,
            meta=meta,
        )
    else:
        final_end = subscription_end
        if final_end is None and product_id in PRODUCTS and product_id != "lifetime":
            final_end = (start_at or current_time) + timedelta(days=PRODUCTS[product_id]["duration_days"])
        sync_subscription_entitlement(
            db,
            user=user,
            source=source,
            product_id=product_id,
            start_at=start_at or current_time,
            end_at=final_end,
            source_ref_type=ref_type,
            source_ref_id=ref_id,
            external_transaction_id=external_transaction_id,
            original_transaction_id=original_transaction_id,
            meta=meta,
        )

    recompute_user_membership(db, user, now=current_time)


class CreateOrderRequest(BaseModel):
    """Create payment order request."""
    product_id: str = Field(..., description="Product ID: monthly, quarterly, yearly, lifetime")
    payment_method: str = Field(..., description="Payment method: wechat, alipay")
    provider_user_id: str = Field(..., description="User provider ID")
    provider: str = Field(default="anonymous", description="Login provider")


class CreateOrderResponse(BaseModel):
    """Create payment order response."""
    success: bool
    order_no: str
    payment_url: str
    expire_at: str
    amount: str
    product_name: str


class OrderStatusResponse(BaseModel):
    """Order status response."""
    order_no: str
    status: str
    product_id: str
    product_name: str
    amount: str
    created_at: str
    paid_at: Optional[str] = None


class AdminGrantMembershipRequest(BaseModel):
    """后台 0 元开通会员请求。"""
    identifier: str = Field(..., min_length=3, max_length=128, description="手机号、邮箱或 provider_user_id")
    product_id: str = Field(default="yearly", description="monthly | quarterly | yearly | lifetime")
    provider: Optional[str] = Field(default=None, description="可选，按登录 provider 精确查找")
    remark: Optional[str] = Field(default=None, max_length=500)
    operator: Optional[str] = Field(default=None, max_length=128)


class AdminGrantMembershipResponse(BaseModel):
    success: bool
    message: str
    user_id: int
    order_no: str
    payment_method: str
    amount: str
    membership: dict


def generate_order_no() -> str:
    """Generate unique order number."""
    timestamp = int(time.time() * 1000)
    random_part = uuid.uuid4().hex[:8].upper()
    return f"JP{timestamp}{random_part}"


def ensure_admin_access(req: Request):
    configured_token = (settings.admin_api_token or "").strip()
    if not configured_token:
        raise HTTPException(status_code=503, detail="管理员接口未配置 admin_api_token")

    authorization = req.headers.get("Authorization", "")
    x_admin_token = req.headers.get("X-Admin-Token", "")
    bearer_token = authorization.replace("Bearer ", "", 1).strip() if authorization.startswith("Bearer ") else ""
    if bearer_token == configured_token or x_admin_token == configured_token:
        return
    raise HTTPException(status_code=401, detail="管理员认证失败")


def _find_user_for_admin_grant(db: Session, identifier: str, provider: Optional[str] = None) -> Optional[User]:
    normalized = (identifier or "").strip()
    if not normalized:
        return None
    query = db.query(User)
    if provider:
        user = query.filter(User.provider == provider, User.provider_user_id == normalized).first()
        if user:
            return user
    user = query.filter(User.phone == normalized).first()
    if user:
        return user
    user = query.filter(User.email == normalized).first()
    if user:
        return user
    return query.filter(User.provider_user_id == normalized).first()


@router.get("/products")
async def get_products():
    """Get available subscription products."""
    return {
        "products": [
            {
                "id": p["id"],
                "name": p["name"],
                "price": str(p["price"]),
                "duration_days": p["duration_days"]
            }
            for p in PRODUCTS.values()
        ]
    }


@router.post("/admin/grant-membership", response_model=AdminGrantMembershipResponse)
async def admin_grant_membership(
    payload: AdminGrantMembershipRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """Create a 0 CNY backend payment order and grant membership through the normal ledger."""
    ensure_admin_access(req)
    product_id = (payload.product_id or "").strip().lower()
    if product_id not in PRODUCTS:
        raise HTTPException(status_code=400, detail="无效的产品ID")

    user = _find_user_for_admin_grant(db, payload.identifier, payload.provider)
    if not user:
        raise HTTPException(status_code=404, detail="未找到用户，请确认手机号或账号已注册")

    now = datetime.utcnow()
    product = PRODUCTS[product_id]
    order_no = f"ADMIN_{now.strftime('%Y%m%d%H%M%S')}_{uuid.uuid4().hex[:10].upper()}"
    transaction_id = f"ADMIN_ZERO_{uuid.uuid4().hex[:16].upper()}"
    subscription_end = None if product_id == "lifetime" else now + timedelta(days=product["duration_days"])
    raw_data = {
        "identifier": payload.identifier,
        "provider": payload.provider,
        "operator": payload.operator,
        "remark": payload.remark,
        "ip": req.client.host if req.client else None,
    }

    existing = db.query(PaymentOrder).filter(PaymentOrder.order_no == order_no).first()
    if existing:
        raise HTTPException(status_code=409, detail="后台订单号冲突，请重试")

    order = PaymentOrder(
        order_no=order_no,
        user_id=user.id,
        product_id=product_id,
        product_name=product["name"],
        amount=Decimal("0.00"),
        currency="CNY",
        payment_method="admin_zero",
        status="paid",
        transaction_id=transaction_id,
        subscription_start=now,
        subscription_end=subscription_end,
        environment="backend",
        platform="admin_dashboard",
        raw_data=_safe_json_dumps(raw_data),
        paid_at=now,
        expire_at=now,
    )
    db.add(order)
    update_user_pro_status(
        user,
        product_id,
        subscription_end=subscription_end,
        db=db,
        source="admin_zero",
        source_ref_type="order_no",
        source_ref_id=order_no,
        start_at=now,
        external_transaction_id=transaction_id,
        meta={**raw_data, "order_no": order_no},
    )
    db.commit()
    db.refresh(user)

    logger.info(
        "[ADMIN_MEMBERSHIP] granted | user_id={} | product={} | order_no={} | operator={}",
        user.id,
        product_id,
        order_no,
        payload.operator or "",
    )
    return AdminGrantMembershipResponse(
        success=True,
        message="后台支付已完成，会员已开通",
        user_id=user.id,
        order_no=order_no,
        payment_method="admin_zero",
        amount="0.00",
        membership=serialize_membership(user),
    )


@router.get("/admin/users/search")
async def admin_search_users(
    req: Request,
    q: str = Query(..., min_length=1, max_length=128),
    db: Session = Depends(get_db),
):
    ensure_admin_access(req)
    keyword = f"%{q.strip()}%"
    rows = (
        db.query(User)
        .filter(
            (User.phone.ilike(keyword))
            | (User.email.ilike(keyword))
            | (User.provider_user_id.ilike(keyword))
            | (User.nickname.ilike(keyword))
        )
        .order_by(User.updated_at.desc())
        .limit(20)
        .all()
    )
    return {
        "success": True,
        "items": [
            {
                "id": user.id,
                "provider": user.provider,
                "provider_user_id": user.provider_user_id,
                "phone": user.phone,
                "email": user.email,
                "nickname": user.nickname,
                "membership": serialize_membership(user),
            }
            for user in rows
        ],
    }


@router.post("/create-order", response_model=CreateOrderResponse)
async def create_order(
    request: CreateOrderRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Create a payment order.
    Returns payment URL for H5 payment page.
    """
    # Validate product
    if request.product_id not in PRODUCTS:
        raise HTTPException(status_code=400, detail="无效的产品ID")

    product = PRODUCTS[request.product_id]

    # Validate payment method
    if request.payment_method not in ['wechat', 'alipay']:
        raise HTTPException(status_code=400, detail="无效的支付方式")

    # Get or create user
    user = db.query(User).filter(
        User.provider == request.provider,
        User.provider_user_id == request.provider_user_id
    ).first()
    if not user:
        # Create user
        user = User(
            provider=request.provider,
            provider_user_id=request.provider_user_id,
            device_platform="harmony",
            last_seen_at=datetime.utcnow(),
            last_ip=req.client.host if req.client else None
        )
        db.add(user)
        db.commit()
        db.refresh(user)

    # Create order
    order_no = generate_order_no()
    expire_at = datetime.utcnow() + timedelta(minutes=30)

    order = PaymentOrder(
        order_no=order_no,
        user_id=user.id,
        product_id=product["id"],
        product_name=product["name"],
        amount=product["price"],
        payment_method=request.payment_method,
        expire_at=expire_at
    )
    db.add(order)
    db.commit()

    # Generate payment URL
    # In production, integrate with actual payment providers
    # For now, return a placeholder payment page URL
    base_url = settings.payment_callback_url or "https://your-domain.com"
    payment_url = f"{base_url}/pay/{order_no}?method={request.payment_method}"

    logger.info(f"Created order {order_no} for user {user.id}, product: {product['name']}")

    return CreateOrderResponse(
        success=True,
        order_no=order_no,
        payment_url=payment_url,
        expire_at=expire_at.isoformat(),
        amount=str(product["price"]),
        product_name=product["name"]
    )


@router.get("/order/{order_no}", response_model=OrderStatusResponse)
async def get_order_status(
    order_no: str,
    db: Session = Depends(get_db)
):
    """Get order status."""
    order = db.query(PaymentOrder).filter(PaymentOrder.order_no == order_no).first()
    if not order:
        raise HTTPException(status_code=404, detail="订单不存在")

    return OrderStatusResponse(
        order_no=order.order_no,
        status=order.status,
        product_id=order.product_id,
        product_name=order.product_name,
        amount=str(order.amount),
        created_at=order.created_at.isoformat(),
        paid_at=order.paid_at.isoformat() if order.paid_at else None
    )


@router.post("/callback/wechat")
async def wechat_callback(
    request: Request,
    db: Session = Depends(get_db)
):
    """
    WeChat Pay callback endpoint.
    TODO: Implement actual WeChat Pay signature verification.
    """
    try:
        body = await request.body()
        # Parse WeChat callback XML/JSON
        # Verify signature
        # Update order status

        logger.info(f"WeChat callback received: {body}")

        # For now, return success
        return {"code": "SUCCESS", "message": "OK"}
    except Exception as e:
        logger.error(f"WeChat callback error: {e}")
        return {"code": "FAIL", "message": str(e)}


@router.post("/callback/alipay")
async def alipay_callback(
    request: Request,
    db: Session = Depends(get_db)
):
    """
    Alipay callback endpoint.
    TODO: Implement actual Alipay signature verification.
    """
    try:
        form_data = await request.form()
        data = dict(form_data)

        logger.info(f"Alipay callback received: {data}")

        # Verify signature
        # Update order status

        return "success"
    except Exception as e:
        logger.error(f"Alipay callback error: {e}")
        return "fail"


@router.post("/verify/{order_no}")
async def verify_payment(
    order_no: str,
    db: Session = Depends(get_db)
):
    """
    Manually verify and complete payment (for testing).
    In production, this should only be triggered by payment callbacks.
    """
    order = db.query(PaymentOrder).filter(PaymentOrder.order_no == order_no).first()
    if not order:
        raise HTTPException(status_code=404, detail="订单不存在")

    if order.status == 'paid':
        return {"success": True, "message": "订单已支付"}

    # Update order status
    order.status = 'paid'
    order.paid_at = datetime.utcnow()
    order.transaction_id = f"TEST_{uuid.uuid4().hex[:16].upper()}"

    # Update user Pro status via entitlement ledger
    user = db.query(User).filter(User.id == order.user_id).first()
    if user:
        update_user_pro_status(
            user,
            order.product_id,
            db=db,
            source=order.payment_method,
            source_ref_type="order_no",
            source_ref_id=order.order_no,
            start_at=order.paid_at or datetime.utcnow(),
            meta={"order_no": order.order_no},
        )

    db.commit()

    logger.info(f"Payment verified for order {order_no}")

    return {
        "success": True,
        "message": "支付成功",
        "is_pro": True,
        "pro_type": order.product_id,
        "pro_expire_at": user.pro_expire_at.isoformat() if user and user.pro_expire_at else None
    }


# ================================
# Apple App Store Integration
# ================================

class AppleTransactionInfo(BaseModel):
    """Apple StoreKit 2 transaction info from iOS client."""
    transaction_id: str = Field(..., description="Unique transaction identifier")
    original_transaction_id: Optional[str] = Field(None, description="Original transaction ID for renewals")
    product_id: str = Field(..., description="Product identifier (e.g., com.jobpal.monthly.pro)")
    purchase_date: int = Field(..., description="Purchase date as Unix timestamp (milliseconds)")
    expires_date: Optional[int] = Field(None, description="Expiration date as Unix timestamp (milliseconds) for subscriptions")
    is_upgraded: Optional[bool] = Field(False, description="Whether this transaction was upgraded")
    environment: Optional[str] = Field("Production", description="'Sandbox' or 'Production'")


class ApplePurchaseSyncRequest(BaseModel):
    """Request to sync Apple purchase to server."""
    transactions: List[AppleTransactionInfo] = Field(..., description="List of active transactions")


class ApplePurchaseSyncResponse(BaseModel):
    """Response from Apple purchase sync."""
    success: bool
    message: str
    is_pro: bool
    pro_type: Optional[str] = None
    pro_expire_at: Optional[str] = None
    synced_transactions: int = 0


def get_current_user_from_token(authorization: str, db: Session) -> User:
    """Extract and verify user from Authorization header."""
    from app.api.routes.auth import verify_token

    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="未提供有效的认证信息")

    token = authorization.replace("Bearer ", "")
    payload = verify_token(token)
    user_id = payload.get("user_id")

    if not user_id:
        raise HTTPException(status_code=401, detail="无效的Token")

    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")

    return user


@router.post("/apple/sync-purchase", response_model=ApplePurchaseSyncResponse)
async def sync_apple_purchase(
    request: ApplePurchaseSyncRequest,
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    db: Session = Depends(get_db)
):
    """
    Sync Apple App Store purchase to server.

    This endpoint receives StoreKit 2 transaction data from iOS client
    and updates the user's Pro status accordingly.

    流程:
    1. 验证用户身份
    2. 将交易记录保存到 payment_orders 表
    3. 更新 users.is_pro 状态
    """
    # Authenticate user
    user = get_current_user_from_token(authorization, db)

    logger.info(f"[APPLE_SYNC] 收到同步请求 | user_id={user.id} | transactions={len(request.transactions)}")

    if not request.transactions:
        return ApplePurchaseSyncResponse(
            success=True,
            message="没有需要同步的交易",
            is_pro=user.is_pro,
            pro_type=user.pro_type,
            pro_expire_at=user.pro_expire_at.isoformat() if user.pro_expire_at else None,
            synced_transactions=0
        )

    synced_count = 0
    duplicate_count = 0
    unknown_product_count = 0
    has_lifetime = False

    for tx in request.transactions:
        # Check if transaction already exists (by transaction_id)
        existing = db.query(PaymentOrder).filter(
            PaymentOrder.transaction_id == tx.transaction_id
        ).first()

        if existing:
            duplicate_count += 1
            logger.info(f"[APPLE_SYNC] 交易已存在 | transaction_id={tx.transaction_id} | product_id={tx.product_id}")
            product_id = APPLE_PRODUCT_MAP.get(tx.product_id)
            if product_id == 'lifetime':
                has_lifetime = True
                sync_subscription_entitlement(
                    db,
                    user=user,
                    source='apple',
                    product_id='lifetime',
                    start_at=existing.subscription_start or existing.paid_at,
                    end_at=None,
                    source_ref_type='transaction_id',
                    source_ref_id=tx.transaction_id,
                    external_transaction_id=tx.transaction_id,
                    original_transaction_id=tx.original_transaction_id,
                    meta=json.loads(existing.raw_data) if existing.raw_data else None,
                )
            continue

        # Map Apple product ID to our product type
        product_id = APPLE_PRODUCT_MAP.get(tx.product_id)
        if not product_id:
            unknown_product_count += 1
            logger.warning(f"[APPLE_SYNC] 未知产品ID | product_id={tx.product_id} | transaction_id={tx.transaction_id}")
            continue

        product = PRODUCTS.get(product_id)
        if not product:
            continue

        # Parse dates
        purchase_date = datetime.utcfromtimestamp(tx.purchase_date / 1000)
        expires_date = None
        if tx.expires_date:
            expires_date = datetime.utcfromtimestamp(tx.expires_date / 1000)

        # Create order record in unified payment_orders table
        order = PaymentOrder(
            order_no=f"APPLE_{tx.transaction_id}",
            user_id=user.id,
            product_id=product_id,
            product_name=product['name'],
            original_product_id=tx.product_id,
            amount=product.get('price_usd', Decimal('0')),
            currency='USD',
            payment_method='apple',
            status='paid',
            transaction_id=tx.transaction_id,
            original_transaction_id=tx.original_transaction_id,
            subscription_start=purchase_date,
            subscription_end=expires_date,
            environment=tx.environment.lower() if tx.environment else 'production',
            platform='ios',
            paid_at=purchase_date,
            raw_data=json.dumps(tx.model_dump())
        )
        db.add(order)
        synced_count += 1

        sync_subscription_entitlement(
            db,
            user=user,
            source='apple',
            product_id=product_id,
            start_at=purchase_date,
            end_at=expires_date if product_id != 'lifetime' else None,
            source_ref_type='transaction_id',
            source_ref_id=tx.transaction_id,
            external_transaction_id=tx.transaction_id,
            original_transaction_id=tx.original_transaction_id,
            meta=tx.model_dump(),
        )

        logger.info(f"[APPLE_SYNC] 保存订单记录 | order_no={order.order_no} | product={product_id} | expires={expires_date}")

        # Track lifetime product separately; effective expiry is recomputed from ledger
        if product_id == 'lifetime':
            has_lifetime = True

    # Update user Pro status
    recompute_user_membership(db, user)
    if has_lifetime:
        logger.info(f"[APPLE_SYNC] 更新为终身会员 | user_id={user.id}")

    db.commit()

    logger.info(
        f"[APPLE_SYNC] 同步完成 | user_id={user.id} | synced={synced_count} | duplicates={duplicate_count} | unknown_products={unknown_product_count} | is_pro={user.is_pro} | pro_type={user.pro_type} | pro_expire_at={user.pro_expire_at.isoformat() if user.pro_expire_at else None}"
    )

    if synced_count == 0 and duplicate_count == 0 and unknown_product_count > 0:
        message = "同步失败:存在未知商品ID"
    elif synced_count > 0:
        message = "同步成功"
    elif duplicate_count > 0:
        message = "交易已同步"
    else:
        message = "无新交易需要同步"

    return ApplePurchaseSyncResponse(
        success=True,
        message=message,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at.isoformat() if user.pro_expire_at else None,
        synced_transactions=synced_count
    )


@router.post("/apple/restore-purchases", response_model=ApplePurchaseSyncResponse)
async def restore_apple_purchases(
    request: ApplePurchaseSyncRequest,
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    db: Session = Depends(get_db)
):
    """
    Restore Apple App Store purchases.

    Similar to sync-purchase but used when user explicitly restores purchases.
    This recalculates Pro status based on all valid transactions.
    """
    # Use the same logic as sync
    return await sync_apple_purchase(request, req, authorization, db)


@router.get("/apple/purchase-status")
async def get_apple_purchase_status(
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    db: Session = Depends(get_db)
):
    """
    Get user's purchase status from server.
    返回用户的 Pro 状态和最近的购买记录。
    """
    user = get_current_user_from_token(authorization, db)

    # Get latest purchase records from unified payment_orders table
    records = db.query(PaymentOrder).filter(
        PaymentOrder.user_id == user.id,
        PaymentOrder.status == 'paid'
    ).order_by(PaymentOrder.paid_at.desc()).limit(10).all()

    return {
        **serialize_membership(user),
        "purchase_count": len(records),
        "recent_purchases": [
            {
                "order_no": r.order_no,
                "transaction_id": r.transaction_id,
                "product_id": r.product_id,
                "product_name": r.product_name,
                "payment_method": r.payment_method,
                "amount": str(r.amount),
                "currency": r.currency,
                "paid_at": r.paid_at.isoformat() if r.paid_at else None,
                "subscription_end": r.subscription_end.isoformat() if r.subscription_end else None,
                "environment": r.environment
            }
            for r in records
        ]
    }


@router.get("/user/pro-status")
async def get_user_pro_status(
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    db: Session = Depends(get_db)
):
    """
    获取用户的 Pro 状态。
    这是检查用户是否为 Pro 的标准 API。

    注意: 用户的 Pro 状态以 users.is_pro 字段为准。
    """
    user = get_current_user_from_token(authorization, db)

    # 检查订阅是否过期（自动更新状态）
    recompute_user_membership(db, user)
    db.commit()

    return serialize_membership(user)


# ================================
# Huawei IAP Integration
# ================================

class HuaweiTransactionInfo(BaseModel):
    """华为 IAP 交易信息,由鸿蒙客户端上报。"""
    product_id: str = Field(..., description="华为商品ID (e.g., com.jobpal.monthly.pro)")
    purchase_token: Optional[str] = Field(None, description="购买凭证")
    purchase_order_id: Optional[str] = Field(None, description="购买订单ID")
    product_type: int = Field(..., description="商品类型: 1=非消耗型, 2=自动续期订阅")
    is_active: bool = Field(True, description="订阅是否生效中")


class HuaweiPurchaseSyncRequest(BaseModel):
    """鸿蒙客户端同步华为 IAP 购买信息请求。"""
    transactions: List[HuaweiTransactionInfo] = Field(..., description="有效交易列表")


class HuaweiPurchaseSyncResponse(BaseModel):
    """华为 IAP 同步响应。"""
    success: bool
    message: str
    is_pro: bool
    pro_type: Optional[str] = None
    pro_expire_at: Optional[str] = None
    synced_transactions: int = 0


def get_current_user_for_harmony(authorization: Optional[str], db: Session) -> Optional[User]:
    """
    获取鸿蒙端用户。
    优先使用 Bearer Token 认证;如无 Token,返回 None。
    """
    if authorization and authorization.startswith("Bearer "):
        return get_current_user_from_token(authorization, db)
    return None


@router.post("/huawei/sync-purchase", response_model=HuaweiPurchaseSyncResponse)
async def sync_huawei_purchase(
    request: HuaweiPurchaseSyncRequest,
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    x_user_id: str = Header(None, alias="X-User-Id"),
    db: Session = Depends(get_db)
):
    """
    同步华为 IAP 购买信息到服务端。

    鸿蒙端购买成功后调用此接口,将交易记录写入 payment_orders 并更新 users.is_pro。
    支持 Bearer Token 认证 和 匿名用户(X-User-Id)。
    """
    # 1. 获取用户
    user = get_current_user_for_harmony(authorization, db)

    if not user and x_user_id:
        # 匿名用户 fallback
        user = db.query(User).filter(
            User.provider == 'anonymous',
            User.provider_user_id == x_user_id
        ).first()
        if not user:
            user = User(
                provider='anonymous',
                provider_user_id=x_user_id,
                device_platform='harmony',
                last_seen_at=datetime.utcnow(),
                last_ip=req.client.host if req.client else None
            )
            db.add(user)
            db.commit()
            db.refresh(user)

    if not user:
        raise HTTPException(status_code=401, detail="未提供有效的用户标识")

    logger.info(f"[HUAWEI_SYNC] 收到同步请求 | user_id={user.id} | transactions={len(request.transactions)}")

    if not request.transactions:
        return HuaweiPurchaseSyncResponse(
            success=True,
            message="没有需要同步的交易",
            is_pro=user.is_pro,
            pro_type=user.pro_type,
            pro_expire_at=user.pro_expire_at.isoformat() if user.pro_expire_at else None,
            synced_transactions=0
        )

    synced_count = 0
    has_lifetime = False

    for tx in request.transactions:
        # 映射华为商品ID到内部产品ID
        product_id = HUAWEI_PRODUCT_MAP.get(tx.product_id)
        if not product_id:
            logger.warning(f"[HUAWEI_SYNC] 未知商品ID | product_id={tx.product_id}")
            continue

        product = PRODUCTS.get(product_id)
        if not product:
            continue

        # 用 purchase_order_id 或 purchase_token 做幂等键
        order_key = tx.purchase_order_id or tx.purchase_token or ''
        if order_key:
            existing = db.query(PaymentOrder).filter(
                PaymentOrder.transaction_id == order_key
            ).first()
            if existing:
                logger.info(f"[HUAWEI_SYNC] 交易已存在 | transaction_id={order_key}")
                if product_id == 'lifetime':
                    has_lifetime = True
                    sync_subscription_entitlement(
                        db,
                        user=user,
                        source='huawei',
                        product_id='lifetime',
                        start_at=existing.subscription_start or existing.paid_at,
                        end_at=None,
                        source_ref_type='purchase_order_id',
                        source_ref_id=order_key,
                        external_transaction_id=order_key,
                        meta=json.loads(existing.raw_data) if existing.raw_data else None,
                    )
                continue

        now = datetime.utcnow()
        duration_days = product['duration_days']
        subscription_end = now + timedelta(days=duration_days) if product_id != 'lifetime' else None

        order = PaymentOrder(
            order_no=f"HUAWEI_{order_key or uuid.uuid4().hex[:16].upper()}",
            user_id=user.id,
            product_id=product_id,
            product_name=product['name'],
            original_product_id=tx.product_id,
            amount=product['price'],
            currency='CNY',
            payment_method='huawei',
            status='paid',
            transaction_id=order_key or None,
            subscription_start=now,
            subscription_end=subscription_end,
            platform='harmony',
            paid_at=now,
            raw_data=json.dumps(tx.model_dump())
        )
        db.add(order)
        synced_count += 1

        sync_subscription_entitlement(
            db,
            user=user,
            source='huawei',
            product_id=product_id,
            start_at=now,
            end_at=subscription_end if product_id != 'lifetime' else None,
            source_ref_type='purchase_order_id',
            source_ref_id=order_key or order.order_no,
            external_transaction_id=order_key or None,
            meta=tx.model_dump(),
        )

        logger.info(f"[HUAWEI_SYNC] 保存订单 | order_no={order.order_no} | product={product_id}")

        if product_id == 'lifetime':
            has_lifetime = True

    # 更新 Pro 状态
    recompute_user_membership(db, user)
    if has_lifetime:
        logger.info(f"[HUAWEI_SYNC] 更新为终身会员 | user_id={user.id}")

    db.commit()

    logger.info(f"[HUAWEI_SYNC] 同步完成 | user_id={user.id} | synced={synced_count} | is_pro={user.is_pro}")

    return HuaweiPurchaseSyncResponse(
        success=True,
        message="同步成功" if synced_count > 0 else "无新交易需要同步",
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at.isoformat() if user.pro_expire_at else None,
        synced_transactions=synced_count
    )


@router.post("/huawei/restore-purchases", response_model=HuaweiPurchaseSyncResponse)
async def restore_huawei_purchases(
    request: HuaweiPurchaseSyncRequest,
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    x_user_id: str = Header(None, alias="X-User-Id"),
    db: Session = Depends(get_db)
):
    """
    恢复华为 IAP 购买。复用 sync 逻辑。
    """
    return await sync_huawei_purchase(request, req, authorization, x_user_id, db)


@router.get("/huawei/purchase-status")
async def get_huawei_purchase_status(
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    x_user_id: str = Header(None, alias="X-User-Id"),
    db: Session = Depends(get_db)
):
    """
    获取鸿蒙用户的购买状态。
    """
    user = get_current_user_for_harmony(authorization, db)

    if not user and x_user_id:
        user = db.query(User).filter(
            User.provider == 'anonymous',
            User.provider_user_id == x_user_id
        ).first()

    if not user:
        raise HTTPException(status_code=401, detail="未提供有效的用户标识")

    # 检查订阅过期
    recompute_user_membership(db, user)
    db.commit()

    records = db.query(PaymentOrder).filter(
        PaymentOrder.user_id == user.id,
        PaymentOrder.status == 'paid'
    ).order_by(PaymentOrder.paid_at.desc()).limit(10).all()

    return {
        "is_pro": user.is_pro,
        "pro_type": user.pro_type,
        "pro_expire_at": user.pro_expire_at.isoformat() if user.pro_expire_at else None,
        "purchase_count": len(records),
        "recent_purchases": [
            {
                "order_no": r.order_no,
                "transaction_id": r.transaction_id,
                "product_id": r.product_id,
                "product_name": r.product_name,
                "payment_method": r.payment_method,
                "amount": str(r.amount),
                "currency": r.currency,
                "paid_at": r.paid_at.isoformat() if r.paid_at else None,
                "subscription_end": r.subscription_end.isoformat() if r.subscription_end else None
            }
            for r in records
        ]
    }
