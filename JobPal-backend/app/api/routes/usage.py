"""
Usage quota API endpoint.
"""
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.user import User
from app.api.dependencies import get_current_user
from app.services.rate_limiter import RateLimiter
from app.schemas.common import APIResponse
from pydantic import BaseModel


class UsageQuotaResponse(BaseModel):
    """Response data for usage quota check."""
    calls_remaining: int
    calls_limit: int
    tokens_remaining: int
    tokens_limit: int
    cost_remaining: float  # 剩余成本额度（元）
    cost_limit: float  # 成本上限（元）
    cost_used: float  # 已使用成本（元）
    date: str
    is_pro: bool


router = APIRouter(prefix="/ai", tags=["Usage"])


@router.get("/quota", response_model=APIResponse[UsageQuotaResponse])
async def get_usage_quota(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Get remaining AI usage quota for current user.
    
    Returns the number of remaining API calls and tokens for today.
    """
    rate_limiter = RateLimiter(db)
    quota = rate_limiter.get_remaining_quota(user)
    
    response_data = UsageQuotaResponse(
        calls_remaining=quota["calls_remaining"],
        calls_limit=quota["calls_limit"],
        tokens_remaining=quota["tokens_remaining"],
        tokens_limit=quota["tokens_limit"],
        cost_remaining=quota.get("cost_remaining", 0.0),
        cost_limit=quota.get("cost_limit", 0.0),
        cost_used=quota.get("cost_used", 0.0),
        date=quota["date"],
        is_pro=user.is_pro or False
    )
    
    return APIResponse.ok(response_data)
