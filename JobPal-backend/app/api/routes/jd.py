"""
JD (Job Description) API endpoints.
"""
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session
from loguru import logger

from app.database import get_db
from app.models.user import User
from app.api.dependencies import get_current_user
from app.services.rate_limiter import RateLimiter, RateLimitExceeded
from app.services.ai_service import AIService, AIServiceError
from app.services.url_fetcher import fetch_jd_from_url, URLFetchError
from app.schemas.common import APIResponse, ErrorCode
from app.schemas.jd import (
    JDMatchRequest,
    JDMatchResponse,
    JDParseRequest,
    JDParseResponse,
    MatchLevel,
    MatchMode,
    WorkPlaceType,
    EmploymentType
)

router = APIRouter(prefix="/ai/jd", tags=["JD"])


@router.post("/match", response_model=APIResponse[JDMatchResponse])
async def match_jd(
    request: JDMatchRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Analyze resume-JD match.
    
    This endpoint compares a resume with a job description and returns
    a match score, highlights, gaps, and suggestions.
    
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
            task_type="jd_match",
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
    
    # Determine JD text based on match mode
    jd_text = request.jd_text
    
    # Mode: URL - fetch JD from URL if provided
    if request.match_mode == MatchMode.URL and request.jd_url and not jd_text:
        try:
            jd_text = await fetch_jd_from_url(request.jd_url)
            logger.info(f"Fetched JD from URL: {request.jd_url}")
        except URLFetchError as e:
            logger.warning(f"Failed to fetch JD from URL: {e.message}")
            return APIResponse.fail(
                code=ErrorCode.URL_FETCH_ERROR,
                message=f"无法从链接获取职位信息: {e.message}",
                details={"url": e.url}
            )
    
    # Mode: INFER - use basic job info for inference
    is_infer_mode = request.match_mode == MatchMode.INFER or (not jd_text and request.job_title)
    
    # Call AI service
    try:
        if is_infer_mode:
            # 推断匹配模式
            result, token_usage = ai_service.match_jd_infer(
                resume_text=request.resume_text,
                job_title=request.job_title,
                company_name=request.company_name,
                location=request.location,
                salary=request.salary,
                output_language=request.output_language
            )
        else:
            # 常规匹配模式
            if not jd_text:
                return APIResponse.fail(
                    code=ErrorCode.INVALID_INPUT,
                    message="请提供职位描述文本或职位链接"
                )
            result, token_usage = ai_service.match_jd(
                resume_text=request.resume_text,
                jd_text=jd_text,
                job_title=request.job_title,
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
            task_type="jd_match",
            model_name=ai_service.model,
            prompt_tokens=token_usage["input_tokens"],
            completion_tokens=token_usage["output_tokens"],
            status="success"
        )
        
        # Parse level
        level_str = result.get("level", "medium").lower()
        try:
            level = MatchLevel(level_str)
        except ValueError:
            level = MatchLevel.MEDIUM
        
        response_data = JDMatchResponse(
            score=result.get("score", 0),
            level=level,
            summary=result.get("summary"),
            highlights=result.get("highlights", []),
            gaps=result.get("gaps", []),
            suggestions_for_resume=result.get("suggestions_for_resume", []),
            suggestions_for_decision=result.get("suggestions_for_decision", "")
        )
        
        return APIResponse.ok(response_data)
        
    except AIServiceError as e:
        logger.error(f"AI service error in JD match: {e.message}")
        
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="jd_match",
            model_name=ai_service.model,
            prompt_tokens=0,
            completion_tokens=0,
            status="error",
            error_code=e.code,
            error_message=e.message
        )
        
        return APIResponse.fail(code=e.code, message=e.message)
    except Exception as e:
        logger.exception(f"Unexpected error in JD match: {str(e)}")
        return APIResponse.fail(code=ErrorCode.INTERNAL_ERROR, message="An unexpected error occurred")


@router.post("/parse", response_model=APIResponse[JDParseResponse])
async def parse_jd(
    request: JDParseRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Parse JD into structured format.
    
    This endpoint takes JD text or URL and returns structured job information.
    If URL is provided, it will attempt to fetch and extract the content.
    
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
            task_type="jd_parse",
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
    
    # Get JD text
    jd_text = request.jd_text
    source_url = None
    
    # If URL provided, try to fetch content
    if request.jd_url and not jd_text:
        try:
            jd_text = await fetch_jd_from_url(request.jd_url)
            source_url = request.jd_url
        except URLFetchError as e:
            logger.warning(f"Failed to fetch JD from URL: {e.message}")
            return APIResponse.fail(
                code=ErrorCode.URL_FETCH_ERROR,
                message=f"无法从链接获取职位信息，请直接粘贴JD文本。错误: {e.message}",
                details={"url": e.url}
            )
    
    if not jd_text:
        return APIResponse.fail(
            code=ErrorCode.INVALID_INPUT,
            message="请提供JD文本或有效的JD链接"
        )
    
    # Call AI service
    try:
        result, token_usage = ai_service.parse_jd(
            jd_text=jd_text,
            source=request.source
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
            task_type="jd_parse",
            model_name=ai_service.model,
            prompt_tokens=token_usage["input_tokens"],
            completion_tokens=token_usage["output_tokens"],
            status="success"
        )
        
        # Parse enums safely
        work_place_type = None
        if result.get("work_place_type"):
            try:
                work_place_type = WorkPlaceType(result["work_place_type"])
            except ValueError:
                pass
        
        employment_type = None
        if result.get("employment_type"):
            try:
                employment_type = EmploymentType(result["employment_type"])
            except ValueError:
                pass
        
        response_data = JDParseResponse(
            job_title=result.get("job_title"),
            company_name=result.get("company_name"),
            location=result.get("location"),
            salary_range=result.get("salary_range"),
            work_place_type=work_place_type,
            experience_level=result.get("experience_level"),
            degree_requirement=result.get("degree_requirement"),
            industry=result.get("industry"),
            employment_type=employment_type,
            responsibilities=result.get("responsibilities", []),
            requirements=result.get("requirements", []),
            tags=result.get("tags", []),
            raw_text_cleaned=result.get("raw_text_cleaned"),
            source_url=source_url or request.jd_url,
            parsed_success=result.get("parsed_success", True)
        )
        
        return APIResponse.ok(response_data)
        
    except AIServiceError as e:
        logger.error(f"AI service error in JD parse: {e.message}")
        
        rate_limiter.log_ai_call(
            user_id=user.id,
            task_type="jd_parse",
            model_name=ai_service.model,
            prompt_tokens=0,
            completion_tokens=0,
            status="error",
            error_code=e.code,
            error_message=e.message
        )
        
        return APIResponse.fail(code=e.code, message=e.message)
    except Exception as e:
        logger.exception(f"Unexpected error in JD parse: {str(e)}")
        return APIResponse.fail(code=ErrorCode.INTERNAL_ERROR, message="An unexpected error occurred")
