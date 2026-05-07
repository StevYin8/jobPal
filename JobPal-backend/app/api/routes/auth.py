"""
Authentication routes for phone login.
"""
from __future__ import annotations

import uuid
import jwt
import httpx
import time
from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session
from loguru import logger
from typing import Optional

from app.api.dependencies import get_db
from app.models.user import User
from app.services.sms_service import SmsService
from app.services.email_service import EmailService
from app.services.sms_rate_limiter import sms_rate_limiter
from app.schemas.auth import (
    SendSmsCodeRequest, SendSmsCodeResponse,
    SendEmailCodeRequest, SendEmailCodeResponse,
    VerifySmsCodeRequest, VerifyEmailCodeRequest, LoginResponse,
    UserProfileResponse, UpdateProfileRequest,
    BindPhoneRequest, BindEmailRequest, HuaweiLoginRequest,
    JobIntentionDetail, ResumeLibraryItem, ResumeLibraryPayload,
    PhonePasswordLoginRequest, PhonePasswordRegisterRequest,
    AppleLoginRequest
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


def parse_resume_library_payload(raw_value: Optional[str]) -> ResumeLibraryPayload:
    """Parse stored resume library JSON safely."""
    if not raw_value:
        return ResumeLibraryPayload()

    try:
        payload = json.loads(raw_value)
        if isinstance(payload, dict):
            return ResumeLibraryPayload(**payload)
        if isinstance(payload, list):
            return ResumeLibraryPayload(resumes=[ResumeLibraryItem(**item) for item in payload if isinstance(item, dict)])
    except (json.JSONDecodeError, TypeError, ValueError) as e:
        logger.warning(f"[RESUME_LIBRARY] parse_failed | err={type(e).__name__}:{str(e)[:120]}")

    return ResumeLibraryPayload()


@router.get("/check-phone")
async def check_phone_exists(
    phone: str,
    db: Session = Depends(get_db)
):
    """
    Check if phone number is already registered.
    Returns: {"exists": true/false, "phone": "masked_phone"}
    """
    logger.info(f"[CHECK_PHONE] 检查手机号 | phone={phone[:3]}****{phone[-4:]}")
    
    # Validate phone format
    import re
    phone_regex = r'^1[3-9]\d{9}$'
    if not re.match(phone_regex, phone):
        raise HTTPException(status_code=400, detail="手机号格式不正确")
    
    # Check if user exists
    user = db.query(User).filter(User.phone == phone).first()
    exists = user is not None
    
    logger.info(f"[CHECK_PHONE] 结果 | phone={phone[:3]}****{phone[-4:]} | exists={exists}")
    
    return {
        "exists": exists,
        "phone": f"{phone[:3]}****{phone[-4:]}"
    }


@router.post("/send-code", response_model=SendSmsCodeResponse)
async def send_sms_code(
    request: SendSmsCodeRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Send SMS verification code to phone number.
    Rate limited by phone, IP, and device_id.
    """
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    device_id = req.headers.get("x-device-id")  # 设备指纹
    
    logger.info(f"[SMS] 收到发送验证码请求 | phone={request.phone[:3]}****{request.phone[-4:]} | ip={client_ip} | device={device_id[:8] if device_id else 'N/A'}... | ua={user_agent[:50]}")
    
    # 多维度风控检查
    is_allowed, reject_reason = sms_rate_limiter.check_rate_limit(
        phone=request.phone,
        ip=client_ip,
        device_id=device_id
    )
    
    if not is_allowed:
        logger.warning(f"[SMS] 风控拦截 | phone={request.phone[:3]}****{request.phone[-4:]} | ip={client_ip} | device={device_id[:8] if device_id else 'N/A'}... | reason={reject_reason}")
        raise HTTPException(
            status_code=429,
            detail=reject_reason
        )
    
    sms_service = SmsService(db)
    
    # Send code (阿里云API会生成验证码并返回)
    success, message, code = await sms_service.send_code(request.phone, client_ip)
    
    if not success:
        logger.error(f"[SMS] 发送失败 | phone={request.phone[:3]}****{request.phone[-4:]} | error={message}")
        raise HTTPException(status_code=500, detail="发送验证码失败，请稍后重试")
    
    # 发送成功后记录
    sms_rate_limiter.record_send(
        phone=request.phone,
        ip=client_ip,
        device_id=device_id
    )
    
    logger.info(f"[SMS] 发送成功 | phone={request.phone[:3]}****{request.phone[-4:]} | code={code}")
    
    return SendSmsCodeResponse(
        success=True,
        message="验证码已发送",
        expires_in=SmsService.CODE_EXPIRE_MINUTES * 60
    )


@router.post("/send-email-code", response_model=SendEmailCodeResponse)
async def send_email_code(
    request: SendEmailCodeRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """Send email verification code for binding email."""
    client_ip = req.client.host if req.client else "unknown"
    email_service = EmailService(db)
    normalized_email = email_service.normalize_email(str(request.email))

    logger.info(f"[EMAIL] 收到发送验证码请求 | email={normalized_email} | ip={client_ip}")

    if not email_service.is_valid_email(normalized_email):
        raise HTTPException(status_code=400, detail="邮箱格式不正确")

    success, message, _code = await email_service.send_code(
        normalized_email,
        purpose="bind_email",
        ip_address=client_ip,
    )

    if not success:
        status_code = 429 if "频繁" in message else 500
        raise HTTPException(status_code=status_code, detail=message)

    return SendEmailCodeResponse(
        success=True,
        message="验证码已发送",
        expires_in=EmailService.CODE_EXPIRE_MINUTES * 60,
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
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        nickname=user.nickname,
        email=user.email,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        ai_consent=user.ai_consent,
        ai_consent_date=user.ai_consent_date,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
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
        f"[PROFILE][GET] ok | trace={trace_id} | user_id={user.id} | phone={phone_masked} | phone_verified={user.phone_verified} | nickname={(user.nickname or '')[:32]} | email={(user.email or '')[:48]} | has_email_verified={user.email_verified} | job_intention={(user.job_intention or '')[:48]} | has_job_detail={bool(job_intention_detail)} | elapsed_ms={elapsed_ms}"
    )
    
    return UserProfileResponse(
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        phone_verified=user.phone_verified,
        nickname=user.nickname,
        avatar_url=user.avatar_url,
        email=user.email,
        email_verified=user.email_verified,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        ai_consent=user.ai_consent,
        ai_consent_date=user.ai_consent_date,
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
        "ai_consent": user.ai_consent,
        "ai_consent_date": user.ai_consent_date.isoformat() if user.ai_consent_date else None,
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
    if request.ai_consent is not None:
        user.ai_consent = request.ai_consent
        if request.ai_consent:
            user.ai_consent_date = request.ai_consent_date or user.ai_consent_date or datetime.utcnow()
        else:
            user.ai_consent_date = None
    elif request.ai_consent_date is not None and user.ai_consent:
        user.ai_consent_date = request.ai_consent_date
    
    user.updated_at = datetime.utcnow()
    db.commit()
    db.refresh(user)

    after_snapshot = {
        "nickname": user.nickname,
        "avatar_url": user.avatar_url,
        "email": user.email,
        "job_intention": user.job_intention,
        "job_intention_detail_len": len(user.job_intention_detail) if user.job_intention_detail else 0,
        "ai_consent": user.ai_consent,
        "ai_consent_date": user.ai_consent_date.isoformat() if user.ai_consent_date else None,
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
        ai_consent=user.ai_consent,
        ai_consent_date=user.ai_consent_date,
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


@router.post("/bind-email")
async def bind_email(
    req: Request,
    request: BindEmailRequest,
    db: Session = Depends(get_db)
):
    """Bind email to current user via token auth and email verification code."""
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)

    email_service = EmailService(db)
    normalized_email = email_service.normalize_email(str(request.email))

    if not email_service.is_valid_email(normalized_email):
        raise HTTPException(status_code=400, detail="邮箱格式不正确")

    if user.email == normalized_email and user.email_verified:
        return {"success": True, "message": "邮箱已绑定并验证", "email": normalized_email}

    existing_user = db.query(User).filter(User.email == normalized_email).first()
    if existing_user and existing_user.id != user.id:
        raise HTTPException(status_code=400, detail="该邮箱已被其他账号绑定")

    is_valid, message = email_service.verify_code(
        normalized_email,
        request.code,
        purpose="bind_email",
    )
    if not is_valid:
        raise HTTPException(status_code=400, detail=message)

    user.email = normalized_email
    user.email_verified = True
    user.updated_at = datetime.utcnow()
    db.commit()

    logger.info(f"[BIND_EMAIL] success | user_id={user.id} | email={normalized_email}")

    return {
        "success": True,
        "message": "邮箱绑定成功",
        "email": normalized_email,
        "email_verified": True,
    }


@router.post("/verify-email-code")
async def verify_email_code(
    req: Request,
    request: VerifyEmailCodeRequest,
    db: Session = Depends(get_db)
):
    """Verify email code and complete current user's email binding."""
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)

    email_service = EmailService(db)
    normalized_email = email_service.normalize_email(str(request.email))

    if not email_service.is_valid_email(normalized_email):
        raise HTTPException(status_code=400, detail="邮箱格式不正确")

    if user.email == normalized_email and user.email_verified:
        return {
            "success": True,
            "message": "邮箱已验证",
            "email": normalized_email,
            "email_verified": True,
        }

    existing_user = db.query(User).filter(User.email == normalized_email).first()
    if existing_user and existing_user.id != user.id:
        raise HTTPException(status_code=400, detail="该邮箱已被其他账号绑定")

    is_valid, message = email_service.verify_code(
        normalized_email,
        request.code,
        purpose="bind_email",
    )
    if not is_valid:
        raise HTTPException(status_code=400, detail=message)

    user.email = normalized_email
    user.email_verified = True
    user.updated_at = datetime.utcnow()
    db.commit()

    logger.info(f"[VERIFY_EMAIL] success | user_id={user.id} | email={normalized_email}")

    return {
        "success": True,
        "message": "邮箱验证成功",
        "email": normalized_email,
        "email_verified": True,
    }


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
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone or "",
        nickname=user.nickname,
        email=user.email,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        ai_consent=user.ai_consent,
        ai_consent_date=user.ai_consent_date,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
        token=token
    )


def hash_password(password: str) -> str:
    """Hash password using SHA256 with salt."""
    salt = "jobpal_salt_2024"
    return hashlib.sha256(f"{password}{salt}".encode()).hexdigest()


def verify_password(password: str, password_hash: str) -> bool:
    """Verify password against hash."""
    # 兼容历史无盐哈希（sha256(password)）
    current_hash = hash_password(password)
    if current_hash == password_hash:
        return True
    legacy_hash = hashlib.sha256(password.encode()).hexdigest()
    return legacy_hash == password_hash


def parse_datetime_value(raw_value) -> datetime | None:
    """Parse datetime from request payload."""
    if raw_value is None or raw_value == "":
        return None
    if isinstance(raw_value, datetime):
        return raw_value
    if isinstance(raw_value, str):
        normalized = raw_value.replace("Z", "+00:00")
        parsed = datetime.fromisoformat(normalized)
        if parsed.tzinfo is not None:
            return parsed.astimezone(timezone.utc).replace(tzinfo=None)
        return parsed
    raise ValueError("invalid datetime value")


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
    
    # 自动升级历史无盐哈希到当前加盐哈希
    legacy_hash = hashlib.sha256(request.password.encode()).hexdigest()
    if user.password_hash == legacy_hash:
        user.password_hash = hash_password(request.password)
        logger.info(f"[PHONE_LOGIN] 已升级旧版密码哈希 | user_id={user.id}")
    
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
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        nickname=user.nickname,
        email=user.email,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        ai_consent=user.ai_consent,
        ai_consent_date=user.ai_consent_date,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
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
    
    return LoginResponse(
        success=True,
        message="注册成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone,
        nickname=user.nickname,
        email=user.email,
        job_intention=user.job_intention,
        job_intention_detail=None,
        ai_consent=user.ai_consent,
        ai_consent_date=user.ai_consent_date,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
        token=token
    )


async def verify_apple_identity_token(identity_token: str) -> dict | None:
    """
    Verify Apple Identity Token (JWT).
    Apple's identity token is a JWT signed by Apple.
    We can decode it to get user info, but for production,
    you should verify the signature using Apple's public keys.
    
    For simplicity, we'll just decode without verification here.
    In production, use PyJWT with Apple's public keys from:
    https://appleid.apple.com/auth/keys
    """
    if not identity_token:
        return None
    
    try:
        # Decode without verification (for development)
        # In production, verify with Apple's public keys
        import base64
        
        # Split the JWT
        parts = identity_token.split('.')
        if len(parts) != 3:
            logger.warning("[APPLE_LOGIN] Invalid identity token format")
            return None
        
        # Decode the payload (second part)
        payload = parts[1]
        # Add padding if needed
        padding = 4 - len(payload) % 4
        if padding != 4:
            payload += '=' * padding
        
        decoded = base64.urlsafe_b64decode(payload)
        token_data = json.loads(decoded)
        
        logger.info(f"[APPLE_LOGIN] Token decoded | sub={token_data.get('sub', 'N/A')[:8]}... | email={token_data.get('email', 'N/A')}")
        return token_data
        
    except Exception as e:
        logger.error(f"[APPLE_LOGIN] Failed to decode identity token: {str(e)}")
        return None


@router.post("/apple-login", response_model=LoginResponse)
async def login_with_apple(
    request: AppleLoginRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Login or register with Apple Sign In.
    
    Apple Sign In provides:
    - apple_user_id: Unique identifier for the user (always available)
    - identity_token: JWT containing user info (always available)
    - authorization_code: One-time code for server-to-server validation
    - given_name, family_name, email: Only available on FIRST login
    
    Note: Apple only provides user details (name, email) on the first login.
    After that, you must store and use the cached values.
    """
    client_ip = req.client.host if req.client else "unknown"
    user_agent = req.headers.get("user-agent", "unknown")
    platform = request.platform or "ios"
    app_version = request.app_version or "unknown"
    provider = "apple"
    
    logger.info(f"[APPLE_LOGIN] 收到Apple登录请求 | apple_user_id={request.apple_user_id[:8]}... | platform={platform} | version={app_version} | ip={client_ip}")
    
    # Try to extract info from identity token
    token_data = None
    if request.identity_token:
        token_data = await verify_apple_identity_token(request.identity_token)
    
    # Get email from token or request
    email = request.email
    if not email and token_data:
        email = token_data.get('email')
    
    # Build nickname from name parts
    nickname = None
    if request.given_name or request.family_name:
        name_parts = []
        if request.family_name:
            name_parts.append(request.family_name)
        if request.given_name:
            name_parts.append(request.given_name)
        nickname = ''.join(name_parts) if name_parts else None
    
    is_new_user = False
    
    # Check if user exists by provider + provider_user_id
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == request.apple_user_id
    ).first()
    
    if user:
        # Existing user - update info
        user.last_seen_at = datetime.utcnow()
        user.last_ip = client_ip
        user.device_platform = platform
        user.app_version = app_version
        
        # Update email if we got it and user doesn't have one
        if email and not user.email:
            user.email = email
            logger.info(f"[APPLE_LOGIN] 更新用户邮箱 | user_id={user.id}")
        
        # Update nickname if we got it and user doesn't have one
        if nickname and not user.nickname:
            user.nickname = nickname
            logger.info(f"[APPLE_LOGIN] 更新用户昵称 | user_id={user.id}")
        
        db.commit()
        logger.info(f"[APPLE_LOGIN] 老用户登录 | user_id={user.id} | apple_user_id={request.apple_user_id[:8]}... | platform={platform}")
    else:
        # New user - create record
        is_new_user = True
        user = User(
            provider=provider,
            provider_user_id=request.apple_user_id,
            email=email,
            nickname=nickname,
            device_platform=platform,
            app_version=app_version,
            last_seen_at=datetime.utcnow(),
            last_ip=client_ip
        )
        db.add(user)
        db.commit()
        db.refresh(user)
        logger.info(f"[APPLE_LOGIN] 新用户注册 | user_id={user.id} | apple_user_id={request.apple_user_id[:8]}... | platform={platform} | email={email or 'N/A'} | nickname={nickname or 'N/A'}")
    
    # Create access token
    token = create_access_token(user.id, user.provider_user_id)
    
    # Parse job intention detail if exists
    job_intention_detail = None
    if user.job_intention_detail:
        try:
            detail_dict = json.loads(user.job_intention_detail)
            job_intention_detail = JobIntentionDetail(**detail_dict)
        except (json.JSONDecodeError, Exception) as e:
            logger.warning(
                f"[APPLE_LOGIN] job_intention_detail_parse_failed | user_id={user.id} | raw_len={len(user.job_intention_detail)} | err={type(e).__name__}:{str(e)[:120]}"
            )
    
    return LoginResponse(
        success=True,
        message="登录成功",
        user_id=user.id,
        anonymous_id=user.provider_user_id,
        phone=user.phone or "",
        nickname=user.nickname,
        email=user.email,
        job_intention=user.job_intention,
        job_intention_detail=job_intention_detail,
        ai_consent=user.ai_consent,
        ai_consent_date=user.ai_consent_date,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
        token=token
    )


# MARK: - Token-based Job Intention API

def get_current_user_from_token(authorization: str, db: Session) -> User:
    """Extract and verify user from Authorization header."""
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


@router.get("/user/job-intention")
async def get_job_intention(
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Get current user's job intention (token-based auth).
    """
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    
    logger.info(f"[JOB_INTENTION][GET] user_id={user.id}")
    
    if not user.job_intention_detail:
        return {
            "job_type": "full_time",
            "work_cities": [],
            "position": "",
            "salary_min": 0,
            "salary_max": 0,
            "industries": [],
            "experience": "junior",
            "education": "bachelor"
        }
    
    try:
        detail_dict = json.loads(user.job_intention_detail)
        return detail_dict
    except (json.JSONDecodeError, Exception) as e:
        logger.warning(f"[JOB_INTENTION][GET] parse_failed | user_id={user.id} | err={str(e)}")
        return {
            "job_type": "full_time",
            "work_cities": [],
            "position": "",
            "salary_min": 0,
            "salary_max": 0,
            "industries": [],
            "experience": "junior",
            "education": "bachelor"
        }


@router.put("/user/job-intention")
async def update_job_intention(
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Update current user's job intention (token-based auth).
    """
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    
    # Parse request body
    try:
        body = await req.json()
    except Exception:
        raise HTTPException(status_code=400, detail="无效的请求数据")
    
    logger.info(f"[JOB_INTENTION][PUT] user_id={user.id} | body_keys={list(body.keys())}")
    
    # Build job intention detail
    detail = {
        "job_type": body.get("job_type", "full_time"),
        "work_cities": body.get("work_cities", []),
        "position": body.get("position", ""),
        "salary_min": body.get("salary_min", 0),
        "salary_max": body.get("salary_max", 0),
        "industries": body.get("industries", []),
        "experience": body.get("experience", "junior"),
        "education": body.get("education", "bachelor")
    }
    
    # Update user
    user.job_intention_detail = json.dumps(detail, ensure_ascii=False)
    user.job_intention = detail.get("position", "")  # Also update legacy field
    user.updated_at = datetime.utcnow()
    db.commit()
    
    logger.info(f"[JOB_INTENTION][PUT] success | user_id={user.id} | position={detail.get('position', '')}")
    
    return {"success": True, "message": "求职意向已更新"}


@router.get("/user/profile")
async def get_user_profile_by_token(
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Get current user's profile (token-based auth).
    """
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    
    logger.info(f"[USER_PROFILE][GET] user_id={user.id}")
    
    job_intention_detail = None
    if user.job_intention_detail:
        try:
            detail_dict = json.loads(user.job_intention_detail)
            job_intention_detail = JobIntentionDetail(**detail_dict)
        except Exception:
            pass
    resume_library = parse_resume_library_payload(user.resume_library_data)
    
    return {
        "user_id": user.id,
        "phone": user.phone,
        "nickname": user.nickname,
        "email": user.email,
        "email_verified": user.email_verified,
        "avatar_url": user.avatar_url,
        "is_pro": user.is_pro,
        "pro_type": user.pro_type,
        "pro_expire_at": user.pro_expire_at,
        "job_intention": user.job_intention,
        "job_intention_detail": job_intention_detail,
        "resume_library": resume_library.model_dump(),
        "ai_consent": user.ai_consent,
        "ai_consent_date": user.ai_consent_date
    }


@router.put("/user/profile")
async def update_user_profile_by_token(
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Update current user's profile (token-based auth).
    """
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    
    try:
        body = await req.json()
    except Exception:
        raise HTTPException(status_code=400, detail="无效的请求数据")
    
    logger.info(f"[USER_PROFILE][PUT] user_id={user.id} | body_keys={list(body.keys())}")
    
    # Update fields
    if "nickname" in body:
        user.nickname = body["nickname"]
    if "email" in body:
        user.email = body["email"]
    if "avatar_url" in body:
        user.avatar_url = body["avatar_url"]
    if "resume_library" in body and body["resume_library"] is not None:
        resume_library = ResumeLibraryPayload(**body["resume_library"])
        user.resume_library_data = resume_library.model_dump_json(exclude_none=True)
    if "ai_consent" in body:
        ai_consent_value = body["ai_consent"]
        if not isinstance(ai_consent_value, bool):
            raise HTTPException(status_code=400, detail="ai_consent 参数格式错误")
        user.ai_consent = ai_consent_value
        if ai_consent_value:
            ai_consent_date_raw = body.get("ai_consent_date")
            try:
                user.ai_consent_date = parse_datetime_value(ai_consent_date_raw) or user.ai_consent_date or datetime.utcnow()
            except ValueError:
                raise HTTPException(status_code=400, detail="ai_consent_date 时间格式错误")
        else:
            user.ai_consent_date = None
    elif "ai_consent_date" in body and user.ai_consent:
        try:
            user.ai_consent_date = parse_datetime_value(body.get("ai_consent_date"))
        except ValueError:
            raise HTTPException(status_code=400, detail="ai_consent_date 时间格式错误")

    user.updated_at = datetime.utcnow()
    db.commit()
    
    logger.info(f"[USER_PROFILE][PUT] success | user_id={user.id}")
    
    return {
        "success": True,
        "message": "用户信息已更新",
        "resume_library": parse_resume_library_payload(user.resume_library_data).model_dump(),
        "ai_consent": user.ai_consent,
        "ai_consent_date": user.ai_consent_date
    }


@router.post("/change-password")
async def change_password(
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Change user password with verification code.
    Password requirements:
    - At least 8 characters
    - At least one uppercase letter
    - At least one number
    - At least one special character
    """
    import re
    
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    
    try:
        body = await req.json()
    except Exception:
        raise HTTPException(status_code=400, detail="无效的请求数据")
    
    phone = body.get("phone")
    code = body.get("code")
    new_password = body.get("new_password")
    
    if not phone or not code or not new_password:
        raise HTTPException(status_code=400, detail="缺少必要参数")
    
    # Verify phone matches user
    if user.phone != phone:
        raise HTTPException(status_code=400, detail="手机号不匹配")
    
    # Verify code
    sms_service = SmsService(db)
    is_valid, message = sms_service.verify_code(phone, code)
    if not is_valid:
        raise HTTPException(status_code=400, detail=message)
    
    # Validate password requirements
    if len(new_password) < 8:
        raise HTTPException(status_code=400, detail="密码长度至少8位")
    
    if not re.search(r'[A-Z]', new_password):
        raise HTTPException(status_code=400, detail="密码必须包含至少一个大写字母")
    
    if not re.search(r'[0-9]', new_password):
        raise HTTPException(status_code=400, detail="密码必须包含至少一个数字")
    
    if not re.search(r'[!@#$%^&*(),.?":{}|<>\[\]\-_=+;\'\\`~]', new_password):
        raise HTTPException(status_code=400, detail="密码必须包含至少一个特殊字符")
    
    # Update password
    user.password_hash = hash_password(new_password)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    logger.info(f"[CHANGE_PASSWORD] success | user_id={user.id} | phone={phone[:3]}****{phone[-4:]}")
    
    return {"success": True, "message": "密码修改成功"}


@router.post("/update-phone")
async def update_phone(
    req: Request,
    db: Session = Depends(get_db)
):
    """
    Update user phone number with verification code.
    Requires:
    - new_phone: The new phone number
    - code: Verification code sent to the new phone
    """
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    
    try:
        body = await req.json()
    except Exception:
        raise HTTPException(status_code=400, detail="无效的请求数据")
    
    new_phone = body.get("new_phone")
    code = body.get("code")
    
    if not new_phone or not code:
        raise HTTPException(status_code=400, detail="缺少必要参数")
    
    # Validate phone format
    import re
    phone_regex = r'^1[3-9]\d{9}$'
    if not re.match(phone_regex, new_phone):
        raise HTTPException(status_code=400, detail="手机号格式不正确")
    
    # Check if new phone is same as current
    if user.phone == new_phone:
        raise HTTPException(status_code=400, detail="新手机号与当前手机号相同")
    
    # Check if new phone already used by another user
    existing_user = db.query(User).filter(User.phone == new_phone).first()
    if existing_user and existing_user.id != user.id:
        raise HTTPException(status_code=400, detail="该手机号已被其他账号使用")
    
    # Verify code
    sms_service = SmsService(db)
    is_valid, message = sms_service.verify_code(new_phone, code)
    if not is_valid:
        raise HTTPException(status_code=400, detail=message)
    
    old_phone = user.phone
    
    # Update phone
    user.phone = new_phone
    user.phone_verified = True
    user.updated_at = datetime.utcnow()
    
    # If user was registered with phone as provider, update provider_user_id too
    if user.provider == 'phone':
        user.provider_user_id = new_phone
    
    db.commit()
    
    logger.info(f"[UPDATE_PHONE] success | user_id={user.id} | old_phone={old_phone[:3] if old_phone else 'N/A'}****{old_phone[-4:] if old_phone else 'N/A'} | new_phone={new_phone[:3]}****{new_phone[-4:]}")
    
    return {"success": True, "message": "手机号修改成功"}
