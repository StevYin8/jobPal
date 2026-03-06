"""
Resume optimization API endpoints.
"""
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session
from loguru import logger

from app.database import get_db
from app.models.user import User
from app.api.dependencies import get_current_user
from app.services.rate_limiter import RateLimiter, RateLimitExceeded
from app.services.ai_service import AIService, AIServiceError
from app.schemas.common import APIResponse, ErrorCode
from app.schemas.resume import (
    ResumeOptimizeRequest,
    ResumeOptimizeResponse,
    OptimizedResume,
    ProjectItem
)

router = APIRouter(prefix="/ai/resume", tags=["Resume"])


@router.post("/optimize", response_model=APIResponse[ResumeOptimizeResponse])
async def optimize_resume(
    request: ResumeOptimizeRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Optimize resume text.
    
    This endpoint takes user's resume text and optionally target job info,
    and returns an optimized version of the resume.
    
    Rate limited: counts against daily AI usage quota.
    """
    # 免费用户不允许使用简历优化功能
    if not user.is_pro:
        return APIResponse.fail(
            code=ErrorCode.PERMISSION_DENIED,
            message="仅 Pro 用户可以使用简历优化功能"
        )
    
    rate_limiter = RateLimiter(db)
    ai_service = AIService()
    
    # Check rate limit
    try:
        rate_limiter.check_limit(user)
    except RateLimitExceeded as e:
        # Log the rate limit event
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="resume_optimize",
            model_name=ai_service.resume_strongest_model,
            prompt_tokens=0,
            completion_tokens=0,
            status="rate_limited",
            error_code=ErrorCode.RATE_LIMIT_EXCEEDED,
            error_message=e.message
        )
        return APIResponse.fail(
            code=ErrorCode.RATE_LIMIT_EXCEEDED,
            message=e.message,
            details={"limit_type": e.limit_type, "current": e.current, "limit": e.limit}
        )
    
    # Call AI service
    try:
        result, token_usage = ai_service.optimize_resume(
            resume_text=request.resume_text,
            target_job_title=request.target_job_title,
            target_jd_text=request.target_jd_text,
            language=request.language,
            tone=request.tone,
            sections=request.sections
        )
        
        # Log successful call（内部会同时更新月度用量和成本）
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="resume_optimize",
            model_name=token_usage.get("model_name", ai_service.resume_strongest_model),
            prompt_tokens=token_usage["input_tokens"],
            completion_tokens=token_usage["output_tokens"],
            status="success"
        )
        
        # Build response
        projects = None
        if result.get("projects"):
            projects = [
                ProjectItem(title=p.get("title", ""), content=p.get("content", ""))
                for p in result["projects"]
            ]
        
        optimized = OptimizedResume(
            summary=result.get("summary"),
            projects=projects,
            skills=result.get("skills"),
            raw_markdown=result.get("raw_markdown", "")
        )
        
        return APIResponse.ok(ResumeOptimizeResponse(optimized_resume=optimized))
        
    except AIServiceError as e:
        logger.error(f"AI service error in resume optimization: {e.message}")
        
        # Log error
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="resume_optimize",
            model_name=ai_service.resume_strongest_model,
            prompt_tokens=0,
            completion_tokens=0,
            status="error",
            error_code=e.code,
            error_message=e.message
        )
        
        return APIResponse.fail(
            code=e.code,
            message=e.message
        )
    except Exception as e:
        logger.exception(f"Unexpected error in resume optimization: {str(e)}")
        
        return APIResponse.fail(
            code=ErrorCode.INTERNAL_ERROR,
            message="An unexpected error occurred"
        )
