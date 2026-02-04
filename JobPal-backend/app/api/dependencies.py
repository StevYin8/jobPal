"""
API dependencies for dependency injection.
"""
from typing import Optional
from fastapi import Header, Request, Depends, HTTPException
from sqlalchemy.orm import Session
import jwt
from loguru import logger

from app.database import get_db
from app.models.user import User
from app.services.user_service import UserService
from app.schemas.common import ErrorCode
from app.config import get_settings

settings = get_settings()

# JWT settings (same as auth.py)
JWT_SECRET = settings.secret_key or "your-secret-key-change-in-production"
JWT_ALGORITHM = "HS256"


def _verify_token(token: str) -> Optional[dict]:
    """Verify and decode JWT token. Returns payload or None if invalid."""
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        return payload
    except (jwt.ExpiredSignatureError, jwt.InvalidTokenError):
        return None


async def get_user_id_header(
    x_user_id: Optional[str] = Header(None, alias="X-User-Id")
) -> Optional[str]:
    """
    Extract X-User-Id header (optional now, since we have token auth).
    """
    return x_user_id


async def get_app_version_header(
    x_app_version: Optional[str] = Header(None, alias="X-App-Version")
) -> Optional[str]:
    """Extract optional X-App-Version header."""
    return x_app_version


async def get_current_user(
    request: Request,
    user_id: Optional[str] = Depends(get_user_id_header),
    app_version: Optional[str] = Depends(get_app_version_header),
    db: Session = Depends(get_db)
) -> User:
    """
    Get current user with token-first authentication strategy.
    
    Authentication priority:
    1. Authorization: Bearer <token> (logged-in users)
    2. X-User-Id header (anonymous users, fallback)
    
    Returns:
        User instance
    """
    client_ip = request.client.host if request.client else None
    
    # 1. 优先检查 Authorization header (Bearer token)
    authorization = request.headers.get("Authorization", "")
    if authorization.startswith("Bearer "):
        token = authorization.replace("Bearer ", "")
        payload = _verify_token(token)
        
        if payload:
            token_user_id = payload.get("user_id")
            if token_user_id:
                user = db.query(User).filter(User.id == token_user_id).first()
                if user:
                    # 更新 last_seen 等信息
                    from datetime import datetime
                    user.last_seen_at = datetime.utcnow()
                    if client_ip:
                        user.last_ip = client_ip
                    if app_version:
                        user.app_version = app_version
                    db.commit()
                    logger.debug(f"Token auth success | user_id={user.id}")
                    return user
        
        # Token 无效，不直接报错，fallback 到 X-User-Id
        logger.debug("Token auth failed, falling back to X-User-Id")
    
    # 2. Fallback 到 X-User-Id (匿名用户)
    if not user_id:
        raise HTTPException(
            status_code=400,
            detail={
                "success": False,
                "data": None,
                "error": {
                    "code": ErrorCode.MISSING_USER_ID,
                    "message": "X-User-Id header is required",
                    "details": None
                }
            }
        )
    
    # Get or create anonymous user
    user_service = UserService(db)
    user = user_service.get_or_create_user(
        provider_user_id=user_id,
        provider="anonymous",
        ip_address=client_ip,
        device_platform="ios",
        app_version=app_version
    )
    
    return user
