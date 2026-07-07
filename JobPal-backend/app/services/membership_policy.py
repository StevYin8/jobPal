"""Shared membership policy for JobPal web, iOS sync, and admin tooling."""
from __future__ import annotations

from datetime import datetime
from typing import Any, Optional

from app.models.user import User


FREE_ACTIVE_JOB_LIMIT = 20
FREE_INTERVIEWS_PER_JOB_LIMIT = 2
FREE_RESUME_LIMIT = 1
FREE_AI_MONTHLY_CALL_LIMIT = 15


def is_user_pro(user: Optional[User]) -> bool:
    if not user:
        return False
    if not user.is_pro:
        return False
    if user.pro_expire_at and user.pro_expire_at <= datetime.utcnow():
        return False
    if user.pro_type == "lifetime":
        return True
    if not user.pro_expire_at:
        return True
    return True


def expire_user_membership_if_needed(user: Optional[User], now: Optional[datetime] = None) -> bool:
    if not user or not user.is_pro or not user.pro_expire_at:
        return False
    current_time = now or datetime.utcnow()
    if user.pro_expire_at > current_time:
        return False
    user.is_pro = False
    user.updated_at = current_time
    return True


def membership_tier(user: Optional[User]) -> str:
    return "pro" if is_user_pro(user) else "free"


def membership_limits(user: Optional[User]) -> dict[str, Any]:
    pro = is_user_pro(user)
    return {
        "tier": "pro" if pro else "free",
        "active_jobs": None if pro else FREE_ACTIVE_JOB_LIMIT,
        "interviews_per_job": None if pro else FREE_INTERVIEWS_PER_JOB_LIMIT,
        "resumes": None if pro else FREE_RESUME_LIMIT,
        "ai_monthly_calls": None if pro else FREE_AI_MONTHLY_CALL_LIMIT,
        "cloud_sync": True,
        "data_export": pro,
        "batch_job_match": pro,
        "multi_resume_versions": pro,
        "advanced_analytics": pro,
        "jojo_long_memory": pro,
    }


def membership_features(user: Optional[User]) -> dict[str, bool]:
    pro = is_user_pro(user)
    return {
        "basic_job_tracking": True,
        "basic_interview_tracking": True,
        "basic_resume_profile": True,
        "basic_ai_chat": True,
        "cloud_sync": True,
        "multi_resume_versions": pro,
        "batch_job_match": pro,
        "advanced_ai_tools": pro,
        "advanced_analytics": pro,
        "data_export": pro,
        "jojo_long_memory": pro,
        "priority_support": pro,
    }


def serialize_membership(user: Optional[User]) -> dict[str, Any]:
    pro = is_user_pro(user)
    return {
        "is_pro": pro,
        "tier": "pro" if pro else "free",
        "pro_type": user.pro_type if user else None,
        "pro_expire_at": user.pro_expire_at.isoformat() if user and user.pro_expire_at else None,
        "badge": "crown" if pro else "free",
        "badge_text": "JobPal Pro" if pro else "Free",
        "limits": membership_limits(user),
        "features": membership_features(user),
    }


def free_limit_message(kind: str, limit: int) -> str:
    messages = {
        "active_jobs": f"免费版最多保留 {limit} 个活跃职位记录，归档或删除部分职位后可继续添加，升级 Pro 可不限量跟进。",
        "interviews_per_job": f"免费版每个职位最多记录 {limit} 场面试，升级 Pro 可记录完整面试流程。",
        "resumes": f"免费版最多保留 {limit} 份简历，升级 Pro 可管理多份简历和岗位版本。",
    }
    return messages.get(kind, "已达到免费版额度，升级 Pro 后可继续使用。")
