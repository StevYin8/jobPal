"""
Streaming API endpoints using Server-Sent Events (SSE).
"""
import json
from fastapi import APIRouter, Depends, Request
from fastapi.encoders import jsonable_encoder
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session
from loguru import logger

from app.database import get_db
from app.models.user import User
from app.api.dependencies import get_current_user
from app.services.rate_limiter import RateLimiter, RateLimitExceeded
from app.services.ai_service_stream import AIStreamService
from app.schemas.common import ErrorCode
from app.schemas.resume import ResumeOptimizeRequest
from app.schemas.jd import JDMatchRequest, JDParseRequest
from app.schemas.interview import InterviewParseRequest

router = APIRouter(prefix="/ai/stream", tags=["Streaming"])


def create_sse_message(data: dict, event: str = "message") -> str:
    """Create SSE formatted message."""
    return f"event: {event}\ndata: {json.dumps(jsonable_encoder(data), ensure_ascii=False)}\n\n"


async def stream_with_rate_limit(
    user: User,
    db: Session,
    task_type: str,
    stream_generator
):
    """
    Wrapper to handle rate limiting and usage tracking for streaming.
    """
    rate_limiter = RateLimiter(db)
    ai_service = AIStreamService()
    
    # Check rate limit first
    try:
        rate_limiter.check_limit(user)
    except RateLimitExceeded as e:
        yield create_sse_message({
            "error": {
                "code": ErrorCode.RATE_LIMIT_EXCEEDED,
                "message": e.message
            }
        }, "error")
        return
    
    # Stream the response
    total_input_tokens = 0
    total_output_tokens = 0
    
    try:
        for chunk in stream_generator:
            if chunk.get("error"):
                yield create_sse_message(chunk, "error")
                break
            
            # Send content chunk
            if chunk.get("content"):
                yield create_sse_message({
                    "content": chunk["content"],
                    "done": chunk["done"]
                })
            
            # Track usage from final chunk
            if chunk.get("done") and chunk.get("usage"):
                total_input_tokens = chunk["usage"]["input_tokens"]
                total_output_tokens = chunk["usage"]["output_tokens"]
                
                # Log successful call（内部会更新月度用量和成本）
                rate_limiter.log_ai_call(
                    user_id=user.id,
                    task_type=task_type,
                    model_name=ai_service.model,
                    prompt_tokens=total_input_tokens,
                    completion_tokens=total_output_tokens,
                    status="success"
                )
                
                # Send done event with usage info
                yield create_sse_message({
                    "done": True,
                    "usage": {
                        "input_tokens": total_input_tokens,
                        "output_tokens": total_output_tokens
                    }
                }, "done")
                
    except Exception as e:
        logger.exception(f"Streaming error: {str(e)}")
        yield create_sse_message({
            "error": {
                "code": "INTERNAL_ERROR",
                "message": str(e)
            }
        }, "error")


@router.post("/resume/optimize")
async def stream_optimize_resume(
    request: ResumeOptimizeRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Stream resume optimization response.
    
    Returns Server-Sent Events (SSE) stream.
    """
    # 免费用户不允许使用简历优化功能
    if not user.is_pro:
        async def error_stream():
            yield create_sse_message({
                "error": {
                    "code": ErrorCode.PERMISSION_DENIED,
                    "message": "仅 Pro 用户可以使用简历优化功能"
                }
            }, "error")
        return StreamingResponse(error_stream(), media_type="text/event-stream")
    
    ai_service = AIStreamService()
    
    generator = ai_service.stream_optimize_resume(
        resume_text=request.resume_text,
        target_job_title=request.target_job_title,
        target_jd_text=request.target_jd_text,
        language=request.language,
        tone=request.tone
    )
    
    return StreamingResponse(
        stream_with_rate_limit(user, db, "resume_optimize", generator),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )


@router.post("/jd/match")
async def stream_match_jd(
    request: JDMatchRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Stream JD matching analysis.
    
    Returns Server-Sent Events (SSE) stream.
    """
    # 免费用户不允许使用 JD 匹配功能
    if not user.is_pro:
        async def error_stream():
            yield create_sse_message({
                "error": {
                    "code": ErrorCode.PERMISSION_DENIED,
                    "message": "仅 Pro 用户可以使用职位匹配功能"
                }
            }, "error")
        return StreamingResponse(error_stream(), media_type="text/event-stream")
    
    ai_service = AIStreamService()
    
    generator = ai_service.stream_match_jd(
        resume_text=request.resume_text,
        jd_text=request.jd_text,
        job_title=request.job_title,
        output_language=request.output_language
    )
    
    return StreamingResponse(
        stream_with_rate_limit(user, db, "jd_match", generator),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )


@router.post("/jd/parse")
async def stream_parse_jd(
    request: JDParseRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Stream JD parsing.
    
    Returns Server-Sent Events (SSE) stream.
    """
    # 免费用户不允许使用 JD 解析功能
    if not user.is_pro:
        async def error_stream():
            yield create_sse_message({
                "error": {
                    "code": ErrorCode.PERMISSION_DENIED,
                    "message": "仅 Pro 用户可以使用职位解析功能"
                }
            }, "error")
        return StreamingResponse(error_stream(), media_type="text/event-stream")
    
    if not request.jd_text:
        async def error_stream():
            yield create_sse_message({
                "error": {
                    "code": ErrorCode.INVALID_INPUT,
                    "message": "请提供JD文本"
                }
            }, "error")
        return StreamingResponse(error_stream(), media_type="text/event-stream")
    
    ai_service = AIStreamService()
    
    generator = ai_service.stream_parse_jd(
        jd_text=request.jd_text,
        source=request.source
    )
    
    return StreamingResponse(
        stream_with_rate_limit(user, db, "jd_parse", generator),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )


@router.post("/interview/parse")
async def stream_parse_interview(
    request: InterviewParseRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Stream interview info parsing.
    
    Returns Server-Sent Events (SSE) stream.
    """
    # 免费用户不允许使用面试解析功能
    if not user.is_pro:
        async def error_stream():
            yield create_sse_message({
                "error": {
                    "code": ErrorCode.PERMISSION_DENIED,
                    "message": "仅 Pro 用户可以使用面试解析功能"
                }
            }, "error")
        return StreamingResponse(error_stream(), media_type="text/event-stream")
    
    ai_service = AIStreamService()
    
    generator = ai_service.stream_parse_interview(
        raw_text=request.raw_text,
        related_job_title=request.related_job_title,
        related_company_name=request.related_company_name,
        output_language=request.output_language
    )
    
    return StreamingResponse(
        stream_with_rate_limit(user, db, "interview_parse", generator),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )
