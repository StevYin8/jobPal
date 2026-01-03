"""
API dependencies for dependency injection.
"""
from typing import Optional
from fastapi import Header, Request, Depends, HTTPException
from sqlalchemy.orm import Session
from app.database import get_db
from app.models.user import User
from app.services.user_service import UserService
from app.schemas.common import ErrorCode


async def get_user_id_header(
    x_user_id: Optional[str] = Header(None, alias="X-User-Id")
) -> str:
    """
    Extract and validate X-User-Id header.
    
    Raises:
        HTTPException: If header is missing
    """
    if not x_user_id:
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
    return x_user_id


async def get_app_version_header(
    x_app_version: Optional[str] = Header(None, alias="X-App-Version")
) -> Optional[str]:
    """Extract optional X-App-Version header."""
    return x_app_version


async def get_current_user(
    request: Request,
    user_id: str = Depends(get_user_id_header),
    app_version: Optional[str] = Depends(get_app_version_header),
    db: Session = Depends(get_db)
) -> User:
    """
    Get or create user from X-User-Id header.
    
    This dependency:
    1. Extracts the provider_user_id from header
    2. Gets or creates the user record
    3. Updates user metadata (IP, app version, last seen)
    
    Returns:
        User instance
    """
    # Get client IP
    client_ip = request.client.host if request.client else None
    
    # Get or create user (default provider is 'anonymous')
    user_service = UserService(db)
    user = user_service.get_or_create_user(
        provider_user_id=user_id,
        provider="anonymous",
        ip_address=client_ip,
        device_platform="ios",
        app_version=app_version
    )
    
    return user
