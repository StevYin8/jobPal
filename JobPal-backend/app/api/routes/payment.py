"""
Payment routes for WeChat Pay, Alipay, and Apple App Store integration.

设计原则：
1. users.is_pro 是唯一真相来源 - 检查用户是否是 Pro，只查这个字段
2. payment_orders 只做交易记录 - 支付成功后更新 users 表
3. 统一订单表支持所有支付方式 (wechat, alipay, apple)
"""
import uuid
import hashlib
import time
import json
import httpx
from datetime import datetime, timedelta
from fastapi import APIRouter, Depends, HTTPException, Request, Header
from sqlalchemy.orm import Session
from sqlalchemy import Column, BigInteger, String, DateTime, Integer, Numeric, Text
from pydantic import BaseModel, Field
from typing import Optional, List
from loguru import logger
from decimal import Decimal

from app.api.dependencies import get_db
from app.models.user import User
from app.database import Base
from app.config import get_settings

settings = get_settings()
router = APIRouter(prefix="/payment", tags=["Payment"])


# ===========================================
# 统一订单表 - 支持所有支付方式
# ===========================================
class PaymentOrder(Base):
    """
    统一支付订单表。
    支持支付方式: wechat, alipay, apple
    
    注意: 这张表只做交易记录，用户的 Pro 状态以 users.is_pro 为准。
    """
    __tablename__ = "payment_orders"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    order_no = Column(String(64), unique=True, nullable=False, index=True)
    user_id = Column(BigInteger, nullable=False, index=True)
    
    # 产品信息
    product_id = Column(String(128), nullable=False)  # 内部产品ID: monthly, quarterly, yearly, lifetime
    product_name = Column(String(128), nullable=False)
    original_product_id = Column(String(128), nullable=True)  # 平台原始ID (Apple: com.jobpal.monthly.pro)
    
    # 金额
    amount = Column(Numeric(10, 2), nullable=False)
    currency = Column(String(8), default='CNY')
    
    # 支付信息
    payment_method = Column(String(32), nullable=False)  # 'wechat', 'alipay', 'apple'
    status = Column(String(32), default='pending')  # 'pending', 'paid', 'failed', 'refunded', 'expired'
    transaction_id = Column(String(128), nullable=True, index=True)  # 支付平台交易ID
    original_transaction_id = Column(String(128), nullable=True, index=True)  # Apple 续费原始交易ID
    
    # 订阅信息
    subscription_start = Column(DateTime, nullable=True)  # 订阅开始时间
    subscription_end = Column(DateTime, nullable=True)  # 订阅结束时间
    
    # 元数据
    environment = Column(String(32), nullable=True)  # 'sandbox' or 'production' (Apple)
    platform = Column(String(32), nullable=True)  # 'ios', 'harmony', 'android'
    raw_data = Column(Text, nullable=True)  # 完整交易数据 (JSON)
    
    # 时间戳
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
    paid_at = Column(DateTime, nullable=True)
    expire_at = Column(DateTime, nullable=True)  # 订单过期时间 (未支付订单)


# ===========================================
# 产品定义
# ===========================================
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
    # 当前鸿蒙商品ID（与 AGC 保持一致）
    'com.jobpal.monthly.pro': 'monthly',
    'com.jobpal.quarterly.pro': 'quarterly',
    'com.jobpal.yearly.pro': 'yearly',
    'com.jobpal.new.lifetime.pro': 'lifetime',
    # 兼容历史商品ID，避免老版本客户端同步失败
    'com.jobpal.lifetime.pro': 'lifetime',
    'jobpal_monthly': 'monthly',
    'jobpal_quarterly': 'quarterly',
    'jobpal_yearly': 'yearly',
    'jobpal_lifetime': 'lifetime',
}


# ===========================================
# 辅助函数
# ===========================================
def update_user_pro_status(user: User, product_id: str, subscription_end: Optional[datetime] = None):
    """
    更新用户的 Pro 状态。
    这是更新 is_pro 的唯一入口，确保逻辑一致。
    
    Args:
        user: 用户对象
        product_id: 内部产品ID (monthly, quarterly, yearly, lifetime)
        subscription_end: 订阅结束时间，如果不提供则根据产品类型计算
    """
    product = PRODUCTS.get(product_id)
    if not product:
        return
    
    user.pro_type = product_id
    
    if product_id == 'lifetime':
        # 终身会员
        user.is_pro = True
        user.pro_expire_at = datetime(9999, 12, 31, 23, 59, 59)
    elif subscription_end:
        # 有明确的结束时间
        user.pro_expire_at = subscription_end
        user.is_pro = subscription_end > datetime.utcnow()
    else:
        # 根据产品时长计算
        duration_days = product['duration_days']
        # 如果当前还在有效期内，叠加时间
        current_expire = user.pro_expire_at
        if current_expire and current_expire > datetime.utcnow() and current_expire < datetime(9000, 1, 1):
            user.pro_expire_at = current_expire + timedelta(days=duration_days)
        else:
            user.pro_expire_at = datetime.utcnow() + timedelta(days=duration_days)
        user.is_pro = True
    
    user.updated_at = datetime.utcnow()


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


def generate_order_no() -> str:
    """Generate unique order number."""
    timestamp = int(time.time() * 1000)
    random_part = uuid.uuid4().hex[:8].upper()
    return f"JP{timestamp}{random_part}"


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
    
    # Update user Pro status
    user = db.query(User).filter(User.id == order.user_id).first()
    if user:
        update_user_pro_status(user, order.product_id)
    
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
    best_expire_date: Optional[datetime] = None
    best_pro_type: Optional[str] = None
    has_lifetime = False
    
    for tx in request.transactions:
        # Check if transaction already exists (by transaction_id)
        existing = db.query(PaymentOrder).filter(
            PaymentOrder.transaction_id == tx.transaction_id
        ).first()
        
        if existing:
            duplicate_count += 1
            logger.info(f"[APPLE_SYNC] 交易已存在 | transaction_id={tx.transaction_id} | product_id={tx.product_id}")
            # 仍然需要考虑该交易的订阅状态
            product_id = APPLE_PRODUCT_MAP.get(tx.product_id)
            if product_id:
                if product_id == 'lifetime':
                    has_lifetime = True
                    best_pro_type = 'lifetime'
                elif not has_lifetime and existing.subscription_end:
                    if best_expire_date is None or existing.subscription_end > best_expire_date:
                        best_expire_date = existing.subscription_end
                        best_pro_type = product_id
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
        
        logger.info(f"[APPLE_SYNC] 保存订单记录 | order_no={order.order_no} | product={product_id} | expires={expires_date}")
        
        # Track best subscription for determining Pro status
        if product_id == 'lifetime':
            has_lifetime = True
            best_pro_type = 'lifetime'
        elif not has_lifetime:
            if expires_date:
                if best_expire_date is None or expires_date > best_expire_date:
                    best_expire_date = expires_date
                    best_pro_type = product_id
            else:
                # 非自动续费产品，根据产品时长计算
                duration_days = product['duration_days']
                calculated_expire = purchase_date + timedelta(days=duration_days)
                if best_expire_date is None or calculated_expire > best_expire_date:
                    best_expire_date = calculated_expire
                    best_pro_type = product_id
    
    # Update user Pro status
    if has_lifetime:
        update_user_pro_status(user, 'lifetime')
        logger.info(f"[APPLE_SYNC] 更新为终身会员 | user_id={user.id}")
    elif best_pro_type and best_expire_date:
        update_user_pro_status(user, best_pro_type, best_expire_date)
        if best_expire_date > datetime.utcnow():
            logger.info(f"[APPLE_SYNC] 更新Pro状态 | user_id={user.id} | type={best_pro_type} | expire={best_expire_date}")
        else:
            logger.info(f"[APPLE_SYNC] 订阅已过期 | user_id={user.id} | expired_at={best_expire_date}")
    
    db.commit()
    
    logger.info(
        f"[APPLE_SYNC] 同步完成 | user_id={user.id} | synced={synced_count} | duplicates={duplicate_count} | unknown_products={unknown_product_count} | is_pro={user.is_pro} | pro_type={user.pro_type} | pro_expire_at={user.pro_expire_at.isoformat() if user.pro_expire_at else None}"
    )
    
    if synced_count == 0 and duplicate_count == 0 and unknown_product_count > 0:
        message = "同步失败：存在未知商品ID"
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
    if user.is_pro and user.pro_expire_at and user.pro_expire_at < datetime.utcnow():
        if user.pro_expire_at < datetime(9000, 1, 1):  # 不是终身会员
            user.is_pro = False
            user.updated_at = datetime.utcnow()
            db.commit()
            logger.info(f"[PRO_STATUS] 订阅已过期，自动更新状态 | user_id={user.id}")
    
    return {
        "is_pro": user.is_pro,
        "pro_type": user.pro_type,
        "pro_expire_at": user.pro_expire_at.isoformat() if user.pro_expire_at else None
    }


# ================================
# Huawei IAP Integration
# ================================

class HuaweiTransactionInfo(BaseModel):
    """华为 IAP 交易信息，由鸿蒙客户端上报。"""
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
    优先使用 Bearer Token 认证；如无 Token，返回 None。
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

    鸿蒙端购买成功后调用此接口，将交易记录写入 payment_orders 并更新 users.is_pro。
    支持 Bearer Token 认证 和 匿名用户（X-User-Id）。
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
    best_pro_type: Optional[str] = None
    best_expire_date: Optional[datetime] = None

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
                # 仍然需要考虑该交易的状态
                if product_id == 'lifetime':
                    has_lifetime = True
                    best_pro_type = 'lifetime'
                elif not has_lifetime and tx.is_active and existing.subscription_end:
                    if best_expire_date is None or existing.subscription_end > best_expire_date:
                        best_expire_date = existing.subscription_end
                        best_pro_type = product_id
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

        logger.info(f"[HUAWEI_SYNC] 保存订单 | order_no={order.order_no} | product={product_id}")

        if product_id == 'lifetime':
            has_lifetime = True
            best_pro_type = 'lifetime'
        elif not has_lifetime and tx.is_active:
            if subscription_end:
                if best_expire_date is None or subscription_end > best_expire_date:
                    best_expire_date = subscription_end
                    best_pro_type = product_id

    # 更新 Pro 状态
    if has_lifetime:
        update_user_pro_status(user, 'lifetime')
        logger.info(f"[HUAWEI_SYNC] 更新为终身会员 | user_id={user.id}")
    elif best_pro_type and best_expire_date:
        update_user_pro_status(user, best_pro_type, best_expire_date)
        logger.info(f"[HUAWEI_SYNC] 更新Pro状态 | user_id={user.id} | type={best_pro_type} | expire={best_expire_date}")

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
    if user.is_pro and user.pro_expire_at and user.pro_expire_at < datetime.utcnow():
        if user.pro_expire_at < datetime(9000, 1, 1):
            user.is_pro = False
            user.updated_at = datetime.utcnow()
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
