"""
Interview parsing API endpoint.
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
from app.schemas.interview import (
    InterviewParseRequest,
    InterviewParseResponse,
    InterviewType
)

router = APIRouter(prefix="/ai/interview", tags=["Interview"])


@router.post("/parse", response_model=APIResponse[InterviewParseResponse])
async def parse_interview(
    request: InterviewParseRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Parse interview notification text.
    
    This endpoint takes raw interview notification text (from email, chat,
    calendar, etc.) and extracts structured interview information.
    
    Rate limited: counts against daily AI usage quota.
    """
    rate_limiter = RateLimiter(db)
    ai_service = AIService()
    
    # Check rate limit
    try:
        usage = rate_limiter.check_limit(user)
    except RateLimitExceeded as e:
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="interview_parse",
            model_name=ai_service.model,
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
    
    # Validate input
    if not request.raw_text or len(request.raw_text.strip()) < 10:
        return APIResponse.fail(
            code=ErrorCode.INVALID_INPUT,
            message="请提供完整的面试通知文本"
        )
    
    # Log request details
    logger.info("=" * 60)
    logger.info("[Interview Parse] 收到解析请求")
    logger.info(f"[Interview Parse] 用户ID: {user.id}")
    logger.info(f"[Interview Parse] 原始文本长度: {len(request.raw_text)}")
    logger.info(f"[Interview Parse] 原始文本内容:\n{request.raw_text}")
    logger.info(f"[Interview Parse] 相关职位: {request.related_job_title}")
    logger.info(f"[Interview Parse] 相关公司: {request.related_company_name}")
    logger.info("=" * 60)
    
    # Call AI service
    try:
        result, token_usage = ai_service.parse_interview(
            raw_text=request.raw_text,
            related_job_title=request.related_job_title,
            related_company_name=request.related_company_name,
            output_language=request.output_language
        )
        
        # Record usage
        rate_limiter.record_usage(
            usage=usage,
            input_tokens=token_usage["input_tokens"],
            output_tokens=token_usage["output_tokens"]
        )
        
        # Log successful call
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="interview_parse",
            model_name=ai_service.model,
            prompt_tokens=token_usage["input_tokens"],
            completion_tokens=token_usage["output_tokens"],
            status="success"
        )
        
        # Parse interview type safely
        interview_type = None
        if result.get("interview_type"):
            try:
                interview_type = InterviewType(result["interview_type"])
            except ValueError:
                pass
        
        response_data = InterviewParseResponse(
            company_name=result.get("company_name"),
            job_title=result.get("job_title"),
            round=result.get("round"),
            round_number=result.get("round_number"),
            interview_type=interview_type,
            start_time=result.get("start_time"),
            end_time=result.get("end_time"),
            timezone=result.get("timezone"),
            location=result.get("location"),
            meeting_link=result.get("meeting_link"),
            contact_person=result.get("contact_person"),
            contact_email=result.get("contact_email"),
            contact_phone=result.get("contact_phone"),
            notes=result.get("notes"),
            parsed_success=result.get("parsed_success", True)
        )
        
        # Log response details
        logger.info("=" * 60)
        logger.info("[Interview Parse] AI解析结果")
        logger.info(f"[Interview Parse] company_name: {response_data.company_name}")
        logger.info(f"[Interview Parse] job_title: {response_data.job_title}")
        logger.info(f"[Interview Parse] round: {response_data.round}")
        logger.info(f"[Interview Parse] interview_type: {response_data.interview_type}")
        logger.info(f"[Interview Parse] start_time: {response_data.start_time}")
        logger.info(f"[Interview Parse] end_time: {response_data.end_time}")
        logger.info(f"[Interview Parse] location: {response_data.location}")
        logger.info(f"[Interview Parse] meeting_link: {response_data.meeting_link}")
        logger.info(f"[Interview Parse] contact_person: {response_data.contact_person}")
        logger.info(f"[Interview Parse] notes: {response_data.notes}")
        logger.info(f"[Interview Parse] parsed_success: {response_data.parsed_success}")
        logger.info(f"[Interview Parse] Token使用: {token_usage}")
        logger.info("=" * 60)
        
        return APIResponse.ok(response_data)
        
    except AIServiceError as e:
        logger.error(f"AI service error in interview parse: {e.message}")
        
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="interview_parse",
            model_name=ai_service.model,
            prompt_tokens=0,
            completion_tokens=0,
            status="error",
            error_code=e.code,
            error_message=e.message
        )
        
        return APIResponse.fail(code=e.code, message=e.message)
    except Exception as e:
        logger.exception(f"Unexpected error in interview parse: {str(e)}")
        return APIResponse.fail(code=ErrorCode.INTERNAL_ERROR, message="An unexpected error occurred")
