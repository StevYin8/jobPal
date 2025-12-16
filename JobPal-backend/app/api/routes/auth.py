"""
Authentication routes for phone login.
"""
import uuid
import jwt
from datetime import datetime, timedelta
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session
from loguru import logger

from app.api.dependencies import get_db
from app.models.user import User
from app.models.social_account import SocialAccount
from app.services.sms_service import SmsService
from app.schemas.auth import (
    SendSmsCodeRequest, SendSmsCodeResponse,
    VerifySmsCodeRequest, LoginResponse,
    UserProfileResponse, UpdateProfileRequest,
    BindPhoneRequest, HuaweiLoginRequest
)
from app.config import get_settings

settings = get_settings()
router = APIRouter(prefix="/auth", tags=["Authentication"])

# JWT settings
JWT_SECRET = settings.secret_key or "your-secret-key-change-in-production"
JWT_ALGORITHM = "HS256"
JWT_EXPIRE_DAYS = 30


def create_access_token(user_id: int, anonymous_id: str) -> str:
    """Create JWT access token."""
    payload = {
        "user_id": user_id,
        "anonymous_id": anonymous_id,
        "exp": datetime.utcnow() + timedelta(days=JWT_EXPIRE_DAYS),
        "iat": datetime.utcnow()
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


def verify_token(token: str) -> dict:
    """Verify and decode JWT token."""
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        return payload
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=401, detail="Token已过期")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=401, detail="无效的Token")


@router.post("/send-code", response_model=SendSmsCodeResponse)
async def send_sms_code(
    request: SendSmsCodeRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Send SMS verification code to phone number.
    Rate limited to 1 request per minute per phone.
    """
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    
    logger.info(f"[SMS] 收到发送验证码请求 | phone={request.phone[:3]}****{request.phone[-4:]} | ip={client_ip} | ua={user_agent[:50]}")
    
    sms_service = SmsService(db)
    
    # Check rate limit
    can_send, wait_seconds = sms_service.can_send_code(request.phone)
    if not can_send:
        logger.warning(f"[SMS] 发送频率限制 | phone={request.phone[:3]}****{request.phone[-4:]} | wait={wait_seconds}s")
        raise HTTPException(
            status_code=429,
            detail=f"请求过于频繁，请{wait_seconds}秒后再试"
        )
    
    # Send code (阿里云API会生成验证码并返回)
    success, message, code = await sms_service.send_code(request.phone, client_ip)
    
    if not success:
        logger.error(f"[SMS] 发送失败 | phone={request.phone[:3]}****{request.phone[-4:]} | error={message}")
        raise HTTPException(status_code=500, detail="发送验证码失败，请稍后重试")
    
    logger.info(f"[SMS] 发送成功 | phone={request.phone[:3]}****{request.phone[-4:]} | code={code}")
    
    return SendSmsCodeResponse(
        success=True,
        message="验证码已发送",
        expires_in=SmsService.CODE_EXPIRE_MINUTES * 60
    )


@router.post("/login", response_model=LoginResponse)
async def login_with_phone(
    request: VerifySmsCodeRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Login or register with phone number and verification code.
    If anonymous_id is provided, link existing data to phone account.
    """
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    platform = request.platform or ("harmony" if "ArkWeb" in user_agent else "ios")
    app_version = request.app_version or "unknown"
    
    logger.info(f"[LOGIN] 收到登录请求 | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform} | version={app_version} | ip={client_ip}")
    
    sms_service = SmsService(db)
    
    # Verify code
    is_valid, message = sms_service.verify_code(request.phone, request.code)
    if not is_valid:
        logger.warning(f"[LOGIN] 验证码错误 | phone={request.phone[:3]}****{request.phone[-4:]} | error={message}")
        raise HTTPException(status_code=400, detail=message)
    
    is_new_user = False
    
    # Check if user exists by phone
    user = db.query(User).filter(User.phone == request.phone).first()
    
    if user:
        # Existing user - update last seen and platform info
        user.last_seen_at = datetime.utcnow()
        user.last_ip = client_ip
        user.platform = platform
        user.app_version = app_version
        db.commit()
        logger.info(f"[LOGIN] 老用户登录 | user_id={user.id} | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform}")
    else:
        # New user - check if we should link to anonymous_id
        if request.anonymous_id:
            user = db.query(User).filter(User.anonymous_id == request.anonymous_id).first()
            if user:
                # Link phone to existing anonymous user
                user.phone = request.phone
                user.phone_verified = True
                user.last_seen_at = datetime.utcnow()
                user.last_ip = client_ip
                user.platform = platform
                user.app_version = app_version
                db.commit()
                logger.info(f"[LOGIN] 匿名用户绑定手机号 | user_id={user.id} | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform}")
        
        if not user:
            # Create new user
            is_new_user = True
            new_anonymous_id = request.anonymous_id or str(uuid.uuid4())
            user = User(
                anonymous_id=new_anonymous_id,
                phone=request.phone,
                phone_verified=True,
                platform=platform,
                app_version=app_version,
                last_seen_at=datetime.utcnow(),
                last_ip=client_ip
            )
            db.add(user)
            db.commit()
            db.refresh(user)
            logger.info(f"[LOGIN] 新用户注册 | user_id={user.id} | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform}")
    
    # Create access token
    token = create_access_token(user.id, user.anonymous_id)
    
    logger.info(f"[LOGIN] 登录成功 | user_id={user.id} | is_new={is_new_user} | platform={platform} | is_pro={user.is_pro}")
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.anonymous_id,
        phone=user.phone,
        nickname=user.nickname,
        is_pro=user.is_pro,
        token=token
    )


@router.get("/profile", response_model=UserProfileResponse)
async def get_profile(
    anonymous_id: str,
    db: Session = Depends(get_db)
):
    """Get user profile by anonymous_id."""
    user = db.query(User).filter(User.anonymous_id == anonymous_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    return UserProfileResponse(
        user_id=user.id,
        anonymous_id=user.anonymous_id,
        phone=user.phone,
        phone_verified=user.phone_verified,
        nickname=user.nickname,
        avatar_url=user.avatar_url,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
        created_at=user.created_at
    )


@router.put("/profile", response_model=UserProfileResponse)
async def update_profile(
    anonymous_id: str,
    request: UpdateProfileRequest,
    db: Session = Depends(get_db)
):
    """Update user profile."""
    user = db.query(User).filter(User.anonymous_id == anonymous_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    if request.nickname is not None:
        user.nickname = request.nickname
    if request.avatar_url is not None:
        user.avatar_url = request.avatar_url
    
    user.updated_at = datetime.utcnow()
    db.commit()
    db.refresh(user)
    
    return UserProfileResponse(
        user_id=user.id,
        anonymous_id=user.anonymous_id,
        phone=user.phone,
        phone_verified=user.phone_verified,
        nickname=user.nickname,
        avatar_url=user.avatar_url,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
        created_at=user.created_at
    )


@router.post("/bind-phone")
async def bind_phone(
    anonymous_id: str,
    request: BindPhoneRequest,
    db: Session = Depends(get_db)
):
    """Bind phone number to existing anonymous user."""
    sms_service = SmsService(db)
    
    # Verify code
    is_valid, message = sms_service.verify_code(request.phone, request.code)
    if not is_valid:
        raise HTTPException(status_code=400, detail=message)
    
    # Check if phone already used
    existing = db.query(User).filter(User.phone == request.phone).first()
    if existing:
        raise HTTPException(status_code=400, detail="该手机号已被其他账号绑定")
    
    # Update user
    user = db.query(User).filter(User.anonymous_id == anonymous_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    user.phone = request.phone
    user.phone_verified = True
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True, "message": "手机号绑定成功"}


@router.post("/huawei-login", response_model=LoginResponse)
async def login_with_huawei(
    request: HuaweiLoginRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Login or register with Huawei Account.
    Uses social_accounts table to store provider info.
    If anonymous_id is provided, link existing data to Huawei account.
    """
    client_ip = req.client.host if req.client else "unknown"
    platform = request.platform or "harmony"
    app_version = request.app_version or "unknown"
    provider = "huawei"
    
    logger.info(f"[HW_LOGIN] 收到华为账号登录请求 | open_id={request.open_id[:8]}... | platform={platform} | version={app_version} | ip={client_ip}")
    
    is_new_user = False
    
    # Check if social account exists
    social_account = db.query(SocialAccount).filter(
        SocialAccount.provider == provider,
        SocialAccount.provider_user_id == request.open_id
    ).first()
    
    if social_account:
        # Existing social account - get user and update info
        user = social_account.user
        user.last_seen_at = datetime.utcnow()
        user.last_ip = client_ip
        user.platform = platform
        user.app_version = app_version
        if request.union_id and not social_account.provider_union_id:
            social_account.provider_union_id = request.union_id
        db.commit()
        logger.info(f"[HW_LOGIN] 老用户登录 | user_id={user.id} | open_id={request.open_id[:8]}... | platform={platform}")
    else:
        # New social login - check if we should link to anonymous_id
        user = None
        if request.anonymous_id:
            user = db.query(User).filter(User.anonymous_id == request.anonymous_id).first()
            if user:
                # Link social account to existing anonymous user
                social_account = SocialAccount(
                    user_id=user.id,
                    provider=provider,
                    provider_user_id=request.open_id,
                    provider_union_id=request.union_id
                )
                db.add(social_account)
                user.last_seen_at = datetime.utcnow()
                user.last_ip = client_ip
                user.platform = platform
                user.app_version = app_version
                db.commit()
                logger.info(f"[HW_LOGIN] 匿名用户绑定华为账号 | user_id={user.id} | open_id={request.open_id[:8]}... | platform={platform}")
        
        if not user:
            # Create new user with social account
            is_new_user = True
            new_anonymous_id = request.anonymous_id or str(uuid.uuid4())
            user = User(
                anonymous_id=new_anonymous_id,
                platform=platform,
                app_version=app_version,
                last_seen_at=datetime.utcnow(),
                last_ip=client_ip
            )
            db.add(user)
            db.flush()  # Get user.id before creating social account
            
            social_account = SocialAccount(
                user_id=user.id,
                provider=provider,
                provider_user_id=request.open_id,
                provider_union_id=request.union_id
            )
            db.add(social_account)
            db.commit()
            db.refresh(user)
            logger.info(f"[HW_LOGIN] 新用户注册 | user_id={user.id} | open_id={request.open_id[:8]}... | platform={platform}")
    
    # Create access token
    token = create_access_token(user.id, user.anonymous_id)
    
    logger.info(f"[HW_LOGIN] 登录成功 | user_id={user.id} | is_new={is_new_user} | platform={platform} | is_pro={user.is_pro}")
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.anonymous_id,
        phone=user.phone or "",
        nickname=user.nickname,
        is_pro=user.is_pro,
        token=token
    )
