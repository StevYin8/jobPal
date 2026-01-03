"""
Payment routes for WeChat Pay and Alipay integration.
Uses H5 payment for cross-platform compatibility.
"""
import uuid
import hashlib
import time
import json
from datetime import datetime, timedelta
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session
from sqlalchemy import Column, BigInteger, String, DateTime, Integer, Numeric
from pydantic import BaseModel, Field
from typing import Optional
from loguru import logger
from decimal import Decimal

from app.api.dependencies import get_db
from app.models.user import User
from app.database import Base
from app.config import get_settings

settings = get_settings()
router = APIRouter(prefix="/payment", tags=["Payment"])


# Payment order model
class PaymentOrder(Base):
    """Payment orders table."""
    __tablename__ = "payment_orders"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    order_no = Column(String(64), unique=True, nullable=False, index=True)
    user_id = Column(BigInteger, nullable=False, index=True)
    product_id = Column(String(64), nullable=False)
    product_name = Column(String(128), nullable=False)
    amount = Column(Numeric(10, 2), nullable=False)
    currency = Column(String(8), default='CNY')
    payment_method = Column(String(32), nullable=False)  # 'wechat', 'alipay'
    status = Column(String(32), default='pending')  # 'pending', 'paid', 'failed', 'refunded'
    transaction_id = Column(String(128), nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    paid_at = Column(DateTime, nullable=True)
    expire_at = Column(DateTime, nullable=False)


# Product definitions
PRODUCTS = {
    'monthly': {
        'id': 'monthly',
        'name': '月度会员',
        'price': Decimal('18.00'),
        'duration_days': 30
    },
    'quarterly': {
        'id': 'quarterly',
        'name': '季度会员',
        'price': Decimal('48.00'),
        'duration_days': 90
    },
    'yearly': {
        'id': 'yearly',
        'name': '年度会员',
        'price': Decimal('98.00'),
        'duration_days': 365
    },
    'lifetime': {
        'id': 'lifetime',
        'name': '终身会员',
        'price': Decimal('198.00'),
        'duration_days': 36500  # ~100 years
    }
}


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
        product = PRODUCTS.get(order.product_id, {})
        duration_days = product.get('duration_days', 30)
        
        user.is_pro = True
        user.pro_type = order.product_id
        
        if order.product_id == 'lifetime':
            # 终身会员设置为 9999-12-31
            user.pro_expire_at = datetime(9999, 12, 31, 23, 59, 59)
        else:
            # 如果用户从终身会员切换到其他类型，或者是新订阅
            # 非终身会员从当前时间开始计算
            current_expire = user.pro_expire_at or datetime.utcnow()
            # 如果之前是终身会员或已过期，从当前时间开始
            if current_expire > datetime(9000, 1, 1) or current_expire < datetime.utcnow():
                current_expire = datetime.utcnow()
            user.pro_expire_at = current_expire + timedelta(days=duration_days)
    
    db.commit()
    
    logger.info(f"Payment verified for order {order_no}")
    
    return {
        "success": True,
        "message": "支付成功",
        "is_pro": True,
        "pro_type": order.product_id,
        "pro_expire_at": user.pro_expire_at.isoformat() if user and user.pro_expire_at else None
    }
