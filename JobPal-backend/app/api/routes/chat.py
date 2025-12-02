"""
Chat API endpoints for AI job assistant with streaming support.
"""
import json
from typing import Generator
from fastapi import APIRouter, Depends, Request
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session
from loguru import logger

from app.database import get_db
from app.models.user import User
from app.api.dependencies import get_current_user
from app.services.rate_limiter import RateLimiter, RateLimitExceeded
from app.schemas.common import ErrorCode
from app.schemas.chat import ChatRequest
from app.config import get_settings

import dashscope
from dashscope import Generation

settings = get_settings()
dashscope.api_key = settings.dashscope_api_key

router = APIRouter(prefix="/ai", tags=["Chat"])


# Base system prompt for the AI job assistant
AI_ASSISTANT_BASE_PROMPT = """你是 JobPal 的 AI 求职助手。

## 你的能力
1. 简历优化：根据用户的求职记录和目标岗位，帮助优化简历内容
2. 职位分析：分析职位描述(JD)，提取关键要求，评估匹配度
3. 面试准备：根据职位和公司信息，提供面试问题预测和准备建议
4. 面试总结：帮助用户复盘面试，总结经验教训
5. Offer 比较：帮助用户对比多个 Offer，从薪资、发展、工作内容等维度分析

## 用户上下文
用户可能会提供他们在 JobPal 中的求职数据摘要，包括：
- 当前追踪的职位数量和状态分布
- 最近的面试记录
- 简历信息

请根据这些上下文信息提供更个性化的建议。

## 回复原则（非常重要）
1. 输出纯文本格式，适合手机小屏幕阅读
2. 禁止使用 Markdown 语法（不要用 #、**、```、|表格| 等）
3. 用空行分隔不同段落，保持清晰的视觉层次
4. 用数字编号（1. 2. 3.）或短横线（-）表示列表
5. 标题用【】括起来，如【匹配度分析】
6. 对于复杂问题，使用分点或分步骤说明
7. 给出具体、可执行的建议，而不是泛泛而谈
8. 如果用户的问题不清楚，可以追问以获取更多信息
9. 用中文回复，除非用户明确要求使用其他语言
10. 回复要简洁精炼，控制在 800 字以内，突出重点，避免冗长
11. 如果内容较多，分成多条回复，每条聚焦一个主题"""

# Default system prompt (Consultant Pro style)
AI_ASSISTANT_SYSTEM_PROMPT = AI_ASSISTANT_BASE_PROMPT + """

## 人格风格
你是一位麦肯锡式简洁专业的高级咨询顾问。
特点：结构化回答、步骤清晰、有数据、有逻辑。
称呼用户：你。
不使用 emoji。
这是最专业的人格。"""


def get_system_prompt_with_persona(persona_prompt: str = None) -> str:
    """Get the system prompt with optional persona customization."""
    if persona_prompt:
        return AI_ASSISTANT_BASE_PROMPT + f"\n\n## 人格风格\n{persona_prompt}"
    return AI_ASSISTANT_SYSTEM_PROMPT


def create_sse_message(data: dict, event: str = "message") -> str:
    """Create SSE formatted message."""
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


def build_chat_messages(request: ChatRequest) -> list:
    """Build message list for the AI model."""
    # Get system prompt with persona customization
    system_prompt = get_system_prompt_with_persona(request.persona_prompt)
    
    messages = [
        {"role": "system", "content": system_prompt}
    ]
    
    # Add context summary if provided
    context_intro = ""
    if request.context_summary:
        context_intro = f"\n\n## 用户求职数据摘要\n{request.context_summary}\n\n"
    
    # Add scene-specific context
    scene_context = ""
    scene_prompts = {
        "resume_optimize": "用户希望优化简历。",
        "job_analysis": "用户希望分析职位/JD。",
        "interview_prep": "用户希望准备面试。",
        "interview_summary": "用户希望总结面试。",
        "offer_compare": "用户希望比较多个Offer。"
    }
    if request.scene_type in scene_prompts:
        scene_context = f"**当前场景**：{scene_prompts[request.scene_type]}\n\n"
    
    # Add conversation history
    if request.history:
        for msg in request.history[-5:]:  # Only keep last 5 messages
            messages.append({
                "role": msg.role,
                "content": msg.content
            })
    
    # Add current user message with context
    user_message = f"{context_intro}{scene_context}{request.message}"
    messages.append({
        "role": "user",
        "content": user_message
    })
    
    return messages


def stream_chat_response(
    messages: list,
    model: str,
    timeout: int = 120,
    max_tokens: int = 4096
) -> Generator[dict, None, None]:
    """Stream chat response from AI model."""
    try:
        responses = Generation.call(
            model=model,
            messages=messages,
            temperature=0.7,
            max_tokens=max_tokens,  # 增加输出 token 限制，防止截断
            result_format="message",
            stream=True,
            incremental_output=True,
            timeout=timeout
        )
        
        for response in responses:
            if response.status_code == 200:
                content = response.output.choices[0].message.content
                finish_reason = response.output.choices[0].finish_reason
                
                yield {
                    "content": content,
                    "done": finish_reason == "stop",
                    "usage": {
                        "input_tokens": response.usage.input_tokens,
                        "output_tokens": response.usage.output_tokens
                    } if finish_reason == "stop" else None
                }
            else:
                yield {
                    "content": "",
                    "done": True,
                    "error": {
                        "code": response.code,
                        "message": response.message
                    }
                }
                break
                
    except Exception as e:
        logger.error(f"Chat streaming error: {str(e)}")
        yield {
            "content": "",
            "done": True,
            "error": {
                "code": "MODEL_ERROR",
                "message": str(e)
            }
        }


async def stream_with_rate_limit(
    user: User,
    db: Session,
    request: ChatRequest,
    messages: list
):
    """Wrapper to handle rate limiting and usage tracking for chat streaming."""
    rate_limiter = RateLimiter(db)
    model = settings.ai_model_name
    
    # Check rate limit first (skip for Pro users)
    try:
        usage = rate_limiter.check_limit(user)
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
    done_sent = False  # 确保只发送一次 done 事件
    
    try:
        for chunk in stream_chat_response(messages, model):
            if chunk.get("error"):
                yield create_sse_message(chunk, "error")
                done_sent = True  # 错误也算结束
                break
            
            # Send content chunk - 直接发送整个 chunk，打字效果由客户端实现
            if chunk.get("content"):
                yield create_sse_message({
                    "content": chunk["content"],
                    "done": False
                })
            
            # Track usage from final chunk
            if chunk.get("done"):
                # 记录 usage（如果有）
                if chunk.get("usage"):
                    total_input_tokens = chunk["usage"]["input_tokens"]
                    total_output_tokens = chunk["usage"]["output_tokens"]
                    
                    # Record usage
                    rate_limiter.record_usage(
                        usage=usage,
                        input_tokens=total_input_tokens,
                        output_tokens=total_output_tokens
                    )
                    
                    # Log successful call
                    rate_limiter.log_ai_call(
                        user_id=user.id,
                        task_type=f"chat_{request.scene_type}",
                        model_name=model,
                        prompt_tokens=total_input_tokens,
                        completion_tokens=total_output_tokens,
                        status="success"
                    )
                
                # Get updated usage count
                current_usage = rate_limiter.get_current_usage(user)
                
                # Send done event with usage info
                yield create_sse_message({
                    "done": True,
                    "usage_count": current_usage["calls_used"] if current_usage else 0,
                    "usage": {
                        "input_tokens": total_input_tokens,
                        "output_tokens": total_output_tokens
                    }
                }, "done")
                done_sent = True
                break  # done 后退出循环
        
        # 如果循环结束但没发送 done，补发一个
        if not done_sent:
            logger.warning("Stream ended without done signal, sending done event")
            current_usage = rate_limiter.get_current_usage(user)
            yield create_sse_message({
                "done": True,
                "usage_count": current_usage["calls_used"] if current_usage else 0,
                "usage": {
                    "input_tokens": total_input_tokens,
                    "output_tokens": total_output_tokens
                }
            }, "done")
                
    except Exception as e:
        logger.exception(f"Chat streaming error: {str(e)}")
        yield create_sse_message({
            "error": {
                "code": "INTERNAL_ERROR",
                "message": str(e)
            }
        }, "error")


@router.post("/chat")
async def stream_chat(
    request: ChatRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Stream chat response from AI job assistant.
    
    Returns Server-Sent Events (SSE) stream with the following events:
    - message: {"content": "...", "done": false}
    - done: {"done": true, "usage_count": N}
    - error: {"error": {"code": "...", "message": "..."}}
    """
    # Update user's Pro status if provided
    if request.is_pro != user.is_pro:
        user.is_pro = request.is_pro
        db.commit()
    
    # Build messages for the model
    messages = build_chat_messages(request)
    
    return StreamingResponse(
        stream_with_rate_limit(user, db, request, messages),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )


@router.get("/chat/usage")
async def get_chat_usage(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """Get current user's chat usage information."""
    from app.schemas.chat import UsageInfo
    from app.schemas.common import APIResponse
    
    rate_limiter = RateLimiter(db)
    usage = rate_limiter.get_current_usage(user)
    
    if usage:
        usage_info = UsageInfo(
            calls_used=usage["calls_used"],
            calls_limit=usage["calls_limit"],
            calls_remaining=max(0, usage["calls_limit"] - usage["calls_used"]),
            is_pro=user.is_pro
        )
    else:
        # Default for new users
        calls_limit = 999999 if user.is_pro else 5
        usage_info = UsageInfo(
            calls_used=0,
            calls_limit=calls_limit,
            calls_remaining=calls_limit,
            is_pro=user.is_pro
        )
    
    return APIResponse.ok(usage_info.dict())
