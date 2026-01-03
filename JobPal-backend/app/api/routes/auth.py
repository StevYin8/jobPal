"""
Authentication routes for phone login.
"""
import uuid
import jwt
import httpx
import time
from datetime import datetime, timedelta
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session
from loguru import logger

from app.api.dependencies import get_db
from app.models.user import User
from app.services.sms_service import SmsService
from app.schemas.auth import (
    SendSmsCodeRequest, SendSmsCodeResponse,
    VerifySmsCodeRequest, LoginResponse,
    UserProfileResponse, UpdateProfileRequest,
    BindPhoneRequest, HuaweiLoginRequest,
    JobIntentionDetail,
    PhonePasswordLoginRequest, PhonePasswordRegisterRequest
)
import json
import hashlib
from app.config import get_settings

settings = get_settings()
router = APIRouter(prefix="/auth", tags=["Authentication"])

# JWT settings
JWT_SECRET = settings.secret_key or "your-secret-key-change-in-production"
JWT_ALGORITHM = "HS256"
JWT_EXPIRE_DAYS = 30


def create_access_token(user_id: int, provider_user_id: str) -> str:
    """Create JWT access token."""
    payload = {
        "user_id": user_id,
        "provider_user_id": provider_user_id,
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
        user.device_platform = platform
        user.app_version = app_version
        db.commit()
        logger.info(f"[LOGIN] 老用户登录 | user_id={user.id} | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform}")
    else:
        # New user - create with phone as provider
        is_new_user = True
        user = User(
            provider='phone',
            provider_user_id=request.phone,
            phone=request.phone,
            phone_verified=True,
            device_platform=platform,
            app_version=app_version,
            last_seen_at=datetime.utcnow(),
            last_ip=client_ip
        )
        db.add(user)
        db.commit()
        db.refresh(user)
        logger.info(f"[LOGIN] 新用户注册 | user_id={user.id} | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform}")
    
    # Create access token
    token = create_access_token(user.id, user.provider_user_id)

    job_intention_detail = None
    if user.job_intention_detail:
        try:
            detail_dict = json.loads(user.job_intention_detail)
            job_intention_detail = JobIntentionDetail(**detail_dict)
        except (json.JSONDecodeError, Exception) as e:
            logger.warning(
                f"[LOGIN] job_intention_detail_parse_failed | user_id={user.id} | raw_len={len(user.job_intention_detail)} | err={type(e).__name__}:{str(e)[:120]}"
            )
    
    logger.info(f"[LOGIN] 登录成功 | user_id={user.id} | is_new={is_new_user} | platform={platform} | is_pro={user.is_pro}")
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        nickname=user.nickname,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        is_pro=user.is_pro,
        token=token
    )


@router.get("/profile", response_model=UserProfileResponse)
async def get_profile(
    provider_user_id: str,
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """Get user profile by provider and provider_user_id."""
    trace_id = uuid.uuid4().hex[:8]
    start = time.perf_counter()
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    safe_provider_user_id = provider_user_id[:8] + "..." if len(provider_user_id) > 12 else provider_user_id
    logger.info(
        f"[PROFILE][GET] start | trace={trace_id} | provider={provider} | provider_user_id={safe_provider_user_id} | ip={client_ip} | ua={user_agent[:80]}"
    )

    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    if not user:
        elapsed_ms = int((time.perf_counter() - start) * 1000)
        logger.warning(
            f"[PROFILE][GET] not_found | trace={trace_id} | provider={provider} | provider_user_id={safe_provider_user_id} | elapsed_ms={elapsed_ms}"
        )
        raise HTTPException(status_code=404, detail="用户不存在")
    
    # 解析求职意向详情
    job_intention_detail = None
    if user.job_intention_detail:
        try:
            detail_dict = json.loads(user.job_intention_detail)
            job_intention_detail = JobIntentionDetail(**detail_dict)
        except (json.JSONDecodeError, Exception) as e:
            logger.warning(
                f"[PROFILE][GET] job_intention_detail_parse_failed | trace={trace_id} | user_id={user.id} | raw_len={len(user.job_intention_detail)} | err={type(e).__name__}:{str(e)[:120]}"
            )

    elapsed_ms = int((time.perf_counter() - start) * 1000)
    phone_masked = None
    if user.phone and len(user.phone) >= 7:
        phone_masked = f"{user.phone[:3]}****{user.phone[-4:]}"
    logger.info(
        f"[PROFILE][GET] ok | trace={trace_id} | user_id={user.id} | phone={phone_masked} | phone_verified={user.phone_verified} | nickname={(user.nickname or '')[:32]} | email={(user.email or '')[:48]} | job_intention={(user.job_intention or '')[:48]} | has_job_detail={bool(job_intention_detail)} | elapsed_ms={elapsed_ms}"
    )
    
    return UserProfileResponse(
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        phone_verified=user.phone_verified,
        nickname=user.nickname,
        avatar_url=user.avatar_url,
        email=user.email,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
        created_at=user.created_at
    )


@router.put("/profile", response_model=UserProfileResponse)
async def update_profile(
    provider_user_id: str,
    request: UpdateProfileRequest,
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """Update user profile."""
    trace_id = uuid.uuid4().hex[:8]
    start = time.perf_counter()
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    safe_provider_user_id = provider_user_id[:8] + "..." if len(provider_user_id) > 12 else provider_user_id
    payload = request.model_dump(exclude_none=True)
    payload_summary = {
        k: ("<object>" if isinstance(v, dict) else str(v)[:80])
        for k, v in payload.items()
    }
    logger.info(
        f"[PROFILE][PUT] start | trace={trace_id} | provider={provider} | provider_user_id={safe_provider_user_id} | ip={client_ip} | ua={user_agent[:80]} | payload_keys={list(payload.keys())} | payload={payload_summary}"
    )

    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    if not user:
        elapsed_ms = int((time.perf_counter() - start) * 1000)
        logger.warning(
            f"[PROFILE][PUT] not_found | trace={trace_id} | provider={provider} | provider_user_id={safe_provider_user_id} | elapsed_ms={elapsed_ms}"
        )
        raise HTTPException(status_code=404, detail="用户不存在")

    before_snapshot = {
        "nickname": user.nickname,
        "avatar_url": user.avatar_url,
        "email": user.email,
        "job_intention": user.job_intention,
        "job_intention_detail_len": len(user.job_intention_detail) if user.job_intention_detail else 0,
    }
    
    if request.nickname is not None:
        user.nickname = request.nickname
    if request.avatar_url is not None:
        user.avatar_url = request.avatar_url
    if request.email is not None:
        user.email = request.email
    if request.job_intention is not None:
        user.job_intention = request.job_intention
    if request.job_intention_detail is not None:
        user.job_intention_detail = json.dumps(request.job_intention_detail.model_dump(), ensure_ascii=False)
    
    user.updated_at = datetime.utcnow()
    db.commit()
    db.refresh(user)

    after_snapshot = {
        "nickname": user.nickname,
        "avatar_url": user.avatar_url,
        "email": user.email,
        "job_intention": user.job_intention,
        "job_intention_detail_len": len(user.job_intention_detail) if user.job_intention_detail else 0,
    }
    elapsed_ms = int((time.perf_counter() - start) * 1000)
    logger.info(
        f"[PROFILE][PUT] committed | trace={trace_id} | user_id={user.id} | before={before_snapshot} | after={after_snapshot} | elapsed_ms={elapsed_ms}"
    )
    
    # 解析求职意向详情用于返回
    job_intention_detail = None
    if user.job_intention_detail:
        try:
            detail_dict = json.loads(user.job_intention_detail)
            job_intention_detail = JobIntentionDetail(**detail_dict)
        except (json.JSONDecodeError, Exception) as e:
            logger.warning(
                f"[PROFILE][PUT] job_intention_detail_parse_failed | trace={trace_id} | user_id={user.id} | raw_len={len(user.job_intention_detail)} | err={type(e).__name__}:{str(e)[:120]}"
            )

    logger.info(
        f"[PROFILE][PUT] ok | trace={trace_id} | user_id={user.id} | has_job_detail={bool(job_intention_detail)}"
    )
    
    return UserProfileResponse(
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        phone_verified=user.phone_verified,
        nickname=user.nickname,
        avatar_url=user.avatar_url,
        email=user.email,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
        created_at=user.created_at
    )


@router.post("/bind-phone")
async def bind_phone(
    provider_user_id: str,
    request: BindPhoneRequest,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """Bind phone number to existing user."""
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
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    user.phone = request.phone
    user.phone_verified = True
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True, "message": "手机号绑定成功"}


async def get_huawei_user_info(authorization_code: str) -> dict | None:
    """
    通过华为授权码获取用户信息（包含手机号）
    步骤1: 用authorization_code换取access_token
    步骤2: 用access_token获取用户信息
    """
    if not authorization_code:
        return None
    
    client_id = settings.huawei_client_id
    client_secret = settings.huawei_client_secret
    
    if not client_id or not client_secret:
        logger.warning("[HW_LOGIN] 华为client_id或client_secret未配置，跳过获取手机号")
        return None
    
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            # 步骤1: 获取access_token
            token_response = await client.post(
                "https://oauth-login.cloud.huawei.com/oauth2/v3/token",
                headers={"Content-Type": "application/x-www-form-urlencoded"},
                data={
                    "client_id": client_id,
                    "client_secret": client_secret,
                    "code": authorization_code,
                    "grant_type": "authorization_code"
                }
            )
            
            if token_response.status_code != 200:
                logger.error(f"[HW_LOGIN] 获取access_token失败: {token_response.text}")
                return None
            
            token_data = token_response.json()
            access_token = token_data.get("access_token")
            
            if not access_token:
                logger.error(f"[HW_LOGIN] access_token为空: {token_data}")
                return None
            
            logger.info("[HW_LOGIN] 成功获取华为access_token")
            
            # 步骤2: 获取用户信息
            user_response = await client.post(
                "https://account.cloud.huawei.com/rest.php?nsp_svc=GOpen.User.getInfo",
                headers={"Content-Type": "application/x-www-form-urlencoded"},
                data={"access_token": access_token}
            )
            
            if user_response.status_code != 200:
                logger.error(f"[HW_LOGIN] 获取用户信息失败: {user_response.text}")
                return None
            
            user_info = user_response.json()
            
            if "error" in user_info:
                logger.error(f"[HW_LOGIN] 华为用户信息接口返回错误: {user_info}")
                return None
            
            logger.info(f"[HW_LOGIN] 成功获取华为用户信息: displayName={user_info.get('displayName')}")
            return user_info
            
    except Exception as e:
        logger.error(f"[HW_LOGIN] 调用华为API异常: {str(e)}")
        return None


@router.post("/huawei-login", response_model=LoginResponse)
async def login_with_huawei(
    request: HuaweiLoginRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Login or register with Huawei Account.
    One user = one record in users table.
    """
    client_ip = req.client.host if req.client else "unknown"
    platform = request.platform or "harmony"
    app_version = request.app_version or "unknown"
    provider = "huawei"
    
    logger.info(f"[HW_LOGIN] 收到华为账号登录请求 | open_id={request.open_id[:8]}... | anonymous_id={request.anonymous_id or 'N/A'} | platform={platform} | version={app_version} | ip={client_ip}")
    
    # 尝试通过华为API获取用户手机号
    # 注意：HarmonyOS NEXT的authorization_code需要使用app_id换取access_token
    # 但华为OAuth API可能需要企业开发者资质才能获取手机号
    huawei_phone = None
    huawei_display_name = None
    if request.authorization_code:
        huawei_user_info = await get_huawei_user_info(request.authorization_code)
        if huawei_user_info:
            huawei_phone = huawei_user_info.get("mobileNumber")  # 真实手机号
            huawei_display_name = huawei_user_info.get("displayName")  # 脱敏手机号
            if huawei_phone:
                logger.info(f"[HW_LOGIN] 从华为获取到手机号: {huawei_display_name}")
    
    is_new_user = False
    
    # Check if user exists by provider + provider_user_id
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == request.open_id
    ).first()
    
    if user:
        # Existing user - update info
        user.last_seen_at = datetime.utcnow()
        user.last_ip = client_ip
        user.device_platform = platform
        user.app_version = app_version
        if request.union_id and not user.provider_union_id:
            user.provider_union_id = request.union_id
        # 更新手机号（如果之前没有）
        if huawei_phone and not user.phone:
            user.phone = huawei_phone
            user.phone_verified = True
            logger.info(f"[HW_LOGIN] 更新用户手机号 | user_id={user.id}")
        db.commit()
        logger.info(f"[HW_LOGIN] 老用户登录 | user_id={user.id} | open_id={request.open_id[:8]}... | platform={platform}")
    else:
        # New user - create record
        is_new_user = True
        user = User(
            provider=provider,
            provider_user_id=request.open_id,
            provider_union_id=request.union_id,
            phone=huawei_phone,
            phone_verified=True if huawei_phone else False,
            device_platform=platform,
            app_version=app_version,
            last_seen_at=datetime.utcnow(),
            last_ip=client_ip
        )
        db.add(user)
        db.commit()
        db.refresh(user)
        logger.info(f"[HW_LOGIN] 新用户注册 | user_id={user.id} | open_id={request.open_id[:8]}... | platform={platform} | phone={huawei_display_name or 'N/A'}")
    
    # Create access token
    token = create_access_token(user.id, user.provider_user_id)
    
    job_intention_detail = None
    if user.job_intention_detail:
        try:
            detail_dict = json.loads(user.job_intention_detail)
            job_intention_detail = JobIntentionDetail(**detail_dict)
        except (json.JSONDecodeError, Exception) as e:
            logger.warning(
                f"[HW_LOGIN] job_intention_detail_parse_failed | user_id={user.id} | raw_len={len(user.job_intention_detail)} | err={type(e).__name__}:{str(e)[:120]}"
            )
    
    logger.info(f"[HW_LOGIN] 登录成功 | user_id={user.id} | is_new={is_new_user} | platform={platform} | is_pro={user.is_pro}")
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone or "",
        nickname=user.nickname,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        is_pro=user.is_pro,
        token=token
    )


def hash_password(password: str) -> str:
    """Hash password using SHA256 with salt."""
    salt = "jobpal_salt_2024"
    return hashlib.sha256(f"{password}{salt}".encode()).hexdigest()


def verify_password(password: str, password_hash: str) -> bool:
    """Verify password against hash."""
    return hash_password(password) == password_hash


@router.post("/phone-login", response_model=LoginResponse)
async def login_with_phone_password(
    request: PhonePasswordLoginRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Login with phone number and password.
    """
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    platform = request.platform or ("harmony" if "ArkWeb" in user_agent else "ios")
    app_version = request.app_version or "unknown"
    
    logger.info(f"[PHONE_LOGIN] 收到手机号密码登录请求 | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform} | version={app_version} | ip={client_ip}")
    
    # Check if user exists by phone
    user = db.query(User).filter(User.phone == request.phone).first()
    
    if not user:
        logger.warning(f"[PHONE_LOGIN] 用户不存在 | phone={request.phone[:3]}****{request.phone[-4:]}")
        raise HTTPException(status_code=400, detail="手机号未注册，请先注册")
    
    if not user.password_hash:
        logger.warning(f"[PHONE_LOGIN] 用户未设置密码 | phone={request.phone[:3]}****{request.phone[-4:]}")
        raise HTTPException(status_code=400, detail="该账号未设置密码，请使用验证码登录")
    
    if not verify_password(request.password, user.password_hash):
        logger.warning(f"[PHONE_LOGIN] 密码错误 | phone={request.phone[:3]}****{request.phone[-4:]}")
        raise HTTPException(status_code=400, detail="密码错误")
    
    # Update last seen
    user.last_seen_at = datetime.utcnow()
    user.last_ip = client_ip
    user.device_platform = platform
    user.app_version = app_version
    db.commit()
    
    # Create access token
    token = create_access_token(user.id, user.provider_user_id)
    
    job_intention_detail = None
    if user.job_intention_detail:
        try:
            detail_dict = json.loads(user.job_intention_detail)
            job_intention_detail = JobIntentionDetail(**detail_dict)
        except (json.JSONDecodeError, Exception) as e:
            logger.warning(f"[PHONE_LOGIN] job_intention_detail_parse_failed | user_id={user.id}")
    
    logger.info(f"[PHONE_LOGIN] 登录成功 | user_id={user.id} | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform}")
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        nickname=user.nickname,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        is_pro=user.is_pro,
        token=token
    )


@router.post("/phone-register", response_model=LoginResponse)
async def register_with_phone_password(
    request: PhonePasswordRegisterRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Register with phone number and password.
    """
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    platform = request.platform or ("harmony" if "ArkWeb" in user_agent else "ios")
    app_version = request.app_version or "unknown"
    
    logger.info(f"[PHONE_REGISTER] 收到手机号密码注册请求 | phone={request.phone[:3]}****{request.phone[-4:]} | platform={platform} | version={app_version} | ip={client_ip}")
    
    # Check if phone already exists
    existing_user = db.query(User).filter(User.phone == request.phone).first()
    if existing_user:
        logger.warning(f"[PHONE_REGISTER] 手机号已注册 | phone={request.phone[:3]}****{request.phone[-4:]}")
        raise HTTPException(status_code=400, detail="该手机号已注册，请直接登录")
    
    # Validate email format if provided
    if request.email:
        import re
        email_regex = r'^[^\s@]+@[^\s@]+\.[^\s@]+$'
        if not re.match(email_regex, request.email):
            raise HTTPException(status_code=400, detail="邮箱格式不正确")
    
    # Create new user
    password_hash = hash_password(request.password)
    user = User(
        provider='phone',
        provider_user_id=request.phone,
        phone=request.phone,
        phone_verified=True,
        password_hash=password_hash,
        nickname=request.nickname,
        email=request.email,
        device_platform=platform,
        app_version=app_version,
        last_seen_at=datetime.utcnow(),
        last_ip=client_ip
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    
    # Create access token
    token = create_access_token(user.id, user.provider_user_id)
    
    logger.info(f"[PHONE_REGISTER] 注册成功 | user_id={user.id} | phone={request.phone[:3]}****{request.phone[-4:]} | nickname={request.nickname or 'N/A'} | platform={platform}")
    
    return LoginResponse(
        success=True,
        message="注册成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        nickname=user.nickname,
        job_intention=user.job_intention,
        job_intention_detail=None,
        is_pro=user.is_pro,
        token=token
    )
