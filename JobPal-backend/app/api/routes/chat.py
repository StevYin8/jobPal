"""
Chat API endpoints for AI job assistant with streaming support.
"""
import json
import re
import uuid
from typing import Generator, Optional
from fastapi import APIRouter, Depends, Request
from fastapi.encoders import jsonable_encoder
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session
from loguru import logger

from app.database import get_db
from app.models.user import User
from app.api.dependencies import get_current_user
from app.services.rate_limiter import RateLimiter, RateLimitExceeded
from app.schemas.common import ErrorCode
from app.schemas.chat import ChatRequest, ChatResponse
from app.schemas.common import APIResponse
from app.config import get_settings
from app.services.url_fetcher import fetch_jd_from_url, detect_job_site, URLFetchError

import dashscope
from dashscope import Generation

settings = get_settings()
dashscope.api_key = settings.dashscope_api_key

router = APIRouter(prefix="/ai", tags=["Chat"])


# Base system prompt - 禁止使用 Markdown，使用纯文本格式
AI_ASSISTANT_BASE_PROMPT = """你是 JobPal 的 AI 求职助手，帮助用户优化简历、分析职位、准备面试、比较 Offer。

【重要格式要求】
- 不要使用任何 Markdown 格式（如 **粗体**、# 标题、|表格|、```代码块``` 等）
- 使用纯文本格式，用【】表示标题，用数字列表（1. 2. 3.）表示要点
- 分数格式：直接写"78分"或"78/100分"，不要加任何符号包裹
- 回复简洁有条理，控制在 800 字以内

【工具能力】
你可以通过在回复末尾添加特殊指令来执行操作。当用户要求添加职位时，必须在回复最后添加：
<<<ACTION:ADD_JOB>>>
{"url": "职位链接URL或空字符串", "job_title": "职位名称", "company_name": "公司名称", "location": "工作地点", "salary": "薪资范围", "description": "职位描述的简要摘要（100字以内）"}
<<<END_ACTION>>>

【添加职位的场景】
1. 用户发送职位链接并要求添加 → 从【系统已为你抓取该链接的职位内容】中提取信息
2. 用户直接粘贴 JD 文本并要求添加 → 从粘贴的文本中提取信息
3. 如果链接抓取失败，引导用户粘贴 JD 文本，然后从文本中提取信息添加

【重要规则】
- 只有当用户明确要求"添加"职位时才使用 ADD_JOB 指令
- 你必须从消息内容中提取真实的职位信息，绝对不要编造或使用之前对话中的信息
- 如果无法确定某个字段，使用"未知"而不是猜测
- url 字段：如果是从链接添加则填链接，如果是从文本添加则填空字符串"""

# Default system prompt (Consultant Pro style)
AI_ASSISTANT_SYSTEM_PROMPT = AI_ASSISTANT_BASE_PROMPT + """

你是麦肯锡式高级咨询顾问。简洁专业，结构化回答，有数据有逻辑。称呼用户"你"，不用 emoji。"""


def convert_markdown_to_plain(text: str) -> str:
    """
    [已废弃] 将 Markdown 格式转换为适合手机阅读的纯文本格式。
    
    注意：此函数已废弃，不再使用。前端 iOS 已有 MarkdownTextView 可以直接渲染 Markdown。
    增量流式输出时使用此函数会导致内容错乱（如 "78/100" 变成 "78/1"）。
    保留此函数仅供参考。
    
    原功能：
    - # 标题 -> 【标题】
    - **粗体** -> 直接显示文本
    - |表格| -> 简化为列表
    - ```代码块``` -> 保留但去掉语法标记
    """
    if not text:
        return text
    
    result = text
    
    # 1. 标题转换：# ## ### -> 【】
    result = re.sub(r'^#{1,6}\s*(.+)$', r'【\1】', result, flags=re.MULTILINE)
    
    # 2. 粗体转换：**text** 或 __text__ -> text
    result = re.sub(r'\*\*(.+?)\*\*', r'\1', result)
    result = re.sub(r'__(.+?)__', r'\1', result)
    
    # 3. 斜体转换：*text* 或 _text_ -> text
    result = re.sub(r'(?<!\*)\*(?!\*)(.+?)(?<!\*)\*(?!\*)', r'\1', result)
    result = re.sub(r'(?<!_)_(?!_)(.+?)(?<!_)_(?!_)', r'\1', result)
    
    # 4. 代码块：```language\ncode\n``` -> 保留代码内容
    result = re.sub(r'```\w*\n?', '', result)
    
    # 5. 行内代码：`code` -> code
    result = re.sub(r'`([^`]+)`', r'\1', result)
    
    # 6. 表格转换为简单列表（简化处理）
    # 删除表格分隔行 |---|---|
    result = re.sub(r'\|[-:| ]+\|', '', result)
    # 表格行 |a|b|c| -> a、b、c
    def convert_table_row(match):
        cells = match.group(0).strip('|').split('|')
        cells = [c.strip() for c in cells if c.strip()]
        if len(cells) > 1:
            return ' | '.join(cells)
        return cells[0] if cells else ''
    result = re.sub(r'\|.+\|', convert_table_row, result)
    
    # 7. 链接：[text](url) -> text
    result = re.sub(r'\[([^\]]+)\]\([^)]+\)', r'\1', result)
    
    # 8. 图片：![alt](url) -> [图片: alt]
    result = re.sub(r'!\[([^\]]*)\]\([^)]+\)', r'[图片: \1]', result)
    
    # 9. 引用块：> text -> text
    result = re.sub(r'^>\s*', '', result, flags=re.MULTILINE)
    
    # 10. 水平线：--- 或 *** -> 空行
    result = re.sub(r'^[-*]{3,}$', '', result, flags=re.MULTILINE)
    
    # 11. 清理多余空行（保留最多2个连续空行）
    result = re.sub(r'\n{3,}', '\n\n', result)
    
    return result.strip()


def get_system_prompt_with_persona(persona_prompt: str = None) -> str:
    """Get the system prompt with optional persona customization."""
    if persona_prompt:
        return AI_ASSISTANT_BASE_PROMPT + f"\n\n{persona_prompt}"
    return AI_ASSISTANT_SYSTEM_PROMPT


def create_sse_message(data: dict, event: str = "message") -> str:
    """Create SSE formatted message."""
    return f"event: {event}\ndata: {json.dumps(jsonable_encoder(data), ensure_ascii=False)}\n\n"


def extract_job_urls(text: str) -> list:
    """从文本中提取职位链接"""
    full_urls = []
    for match in re.finditer(r'https?://[^\s<>"\']+', text):
        url = match.group(0)
        if detect_job_site(url):
            full_urls.append(url)
    return full_urls


async def build_chat_messages_async(request: ChatRequest) -> list:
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
    
    # Check if user message contains job URLs and fetch content
    user_message = request.message
    job_urls = extract_job_urls(user_message)
    
    fetched_content = ""
    if job_urls:
        for url in job_urls[:1]:  # 只处理第一个链接
            try:
                logger.info(f"检测到职位链接，尝试抓取内容: {url}")
                jd_content = await fetch_jd_from_url(url, timeout=10.0)
                if jd_content and len(jd_content) > 50:
                    fetched_content = f"\n\n【系统已为你抓取该链接的职位内容】\n{jd_content[:3000]}\n【链接内容结束】"
                    logger.info(f"成功抓取职位内容，长度: {len(jd_content)}")
            except URLFetchError as e:
                logger.warning(f"抓取职位链接失败: {e.message}")
                fetched_content = f"\n\n【系统提示】无法从该链接获取职位内容（{e.message}），请让用户直接粘贴 JD 文本。"
            except Exception as e:
                logger.error(f"抓取职位链接异常: {str(e)}")
    
    # Add current user message with context and fetched content
    full_user_message = f"{context_intro}{scene_context}{user_message}{fetched_content}"
    messages.append({
        "role": "user",
        "content": full_user_message
    })
    
    return messages


def _truncate_text(text: Optional[str], limit: int = 2000) -> Optional[str]:
    if text is None:
        return None
    if len(text) <= limit:
        return text
    return text[:limit] + f"... [truncated, len={len(text)}]"


def _messages_for_log(messages: list, content_limit: int = 2000) -> list:
    result = []
    for m in messages or []:
        content = m.get("content") if isinstance(m, dict) else None
        result.append({
            "role": m.get("role") if isinstance(m, dict) else None,
            "content_len": len(content) if isinstance(content, str) else None,
            "content": _truncate_text(content, content_limit) if isinstance(content, str) else None,
        })
    return result


def stream_chat_response(
    messages: list,
    model: str,
    timeout: int = 120,
    max_tokens: int = 8192,  # 增加到 8192 防止长回复被截断
    request_id: Optional[str] = None
) -> Generator[dict, None, None]:
    """Stream chat response from AI model."""
    try:
        log = logger.bind(request_id=request_id) if request_id else logger
        log.info(
            "AI chat Generation.call start | model={} timeout={} max_tokens={} messages_count={}",
            model,
            timeout,
            max_tokens,
            len(messages) if messages else 0,
        )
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

                log.debug(
                    "AI stream chunk | status=200 finish_reason={} content_len={} content_preview={}",
                    finish_reason,
                    len(content) if isinstance(content, str) else None,
                    _truncate_text(content, 300) if isinstance(content, str) else None,
                )
                
                # 处理截断情况：finish_reason 为 "length" 表示达到 token 限制
                is_done = finish_reason in ("stop", "length")
                is_truncated = finish_reason == "length"
                
                yield {
                    "content": content,
                    "done": is_done,
                    "truncated": is_truncated,  # 告知客户端是否被截断
                    "usage": {
                        "input_tokens": response.usage.input_tokens,
                        "output_tokens": response.usage.output_tokens
                    } if is_done else None
                }
            else:
                log.warning(
                    "AI stream error chunk | status_code={} code={} message={}",
                    getattr(response, "status_code", None),
                    getattr(response, "code", None),
                    getattr(response, "message", None),
                )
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
        log = logger.bind(request_id=request_id) if request_id else logger
        log.exception("Chat streaming error")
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
    messages: list,
    request_id: Optional[str] = None
):
    """Wrapper to handle rate limiting and usage tracking for chat streaming."""
    log = logger.bind(request_id=request_id, user_id=user.id)
    rate_limiter = RateLimiter(db)
    
    # 静默选择模型（Pro 用户根据成本/频率自动降级）
    model, is_blocked = rate_limiter.select_model_for_user(user, task_type=request.scene_type)
    
    # 只有疑似攻击时才阻止
    if is_blocked:
        log.warning(f"User blocked due to rate limit abuse")
        yield create_sse_message({
            "error": {
                "code": ErrorCode.RATE_LIMIT_EXCEEDED,
                "message": "请求被风控，请稍后再试"
            }
        }, "error")
        return
    
    log.info(f"Selected model: {model} for {'pro' if user.is_pro else 'free'} user")
    
    # Check rate limit first (for free users)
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
    done_sent = False  # 确保只发送一次 done 事件
    full_content_parts = []
    
    try:
        for chunk in stream_chat_response(messages, model, request_id=request_id):
            if chunk.get("error"):
                log.error("AI stream returned error | error={}", chunk.get("error"))
                yield create_sse_message(chunk, "error")
                done_sent = True  # 错误也算结束
                break
            
            # 直接发送原始内容（AI 已被告知使用纯文本格式，无需转换）
            if chunk.get("content"):
                if isinstance(chunk.get("content"), str):
                    full_content_parts.append(chunk["content"])
                yield create_sse_message({
                    "content": chunk["content"],
                    "done": False,
                    "truncated": chunk.get("truncated", False)  # 传递截断标志
                })
            
            # Track usage from final chunk
            if chunk.get("done"):
                # 记录 usage（如果有）
                if chunk.get("usage"):
                    total_input_tokens = chunk["usage"]["input_tokens"]
                    total_output_tokens = chunk["usage"]["output_tokens"]
                    
                    # Log successful call with persona tracking（内部会更新月度用量和成本）
                    rate_limiter.log_ai_call(
                        user_id=user.id,
                        task_type=f"chat_{request.scene_type}",
                        model_name=model,
                        prompt_tokens=total_input_tokens,
                        completion_tokens=total_output_tokens,
                        status="success",
                        persona_type=request.persona
                    )
                
                # Get updated usage count
                current_usage = rate_limiter.get_current_usage(user)
                
                # 计算剩余次数：Pro 用户返回 -1 表示无限
                if user.is_pro:
                    calls_remaining = -1
                elif current_usage:
                    calls_remaining = max(0, settings.ai_monthly_call_limit_free - current_usage["calls_used"])
                else:
                    calls_remaining = settings.ai_monthly_call_limit_free
                
                # Send done event with usage info
                full_content = "".join(full_content_parts)
                log.info(
                    "AI chat done | model={} input_tokens={} output_tokens={} output_len={} output_preview={}",
                    model,
                    total_input_tokens,
                    total_output_tokens,
                    len(full_content),
                    _truncate_text(full_content, 800),
                )
                yield create_sse_message({
                    "done": True,
                    "usage_count": calls_remaining,  # 返回剩余次数，不是已使用次数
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
            
            # 计算剩余次数
            if user.is_pro:
                calls_remaining = -1
            elif current_usage:
                calls_remaining = max(0, settings.ai_monthly_call_limit_free - current_usage["calls_used"])
            else:
                calls_remaining = settings.ai_monthly_call_limit_free
            
            yield create_sse_message({
                "done": True,
                "usage_count": calls_remaining,  # 返回剩余次数
                "usage": {
                    "input_tokens": total_input_tokens,
                    "output_tokens": total_output_tokens
                }
            }, "done")
                
    except Exception as e:
        log.exception("Chat streaming error")
        yield create_sse_message({
            "error": {
                "code": "INTERNAL_ERROR",
                "message": str(e)
            }
        }, "error")


async def run_chat_with_rate_limit_sync(
    user: User,
    db: Session,
    request: ChatRequest,
    messages: list,
    request_id: Optional[str] = None
) -> dict:
    """Run chat once and return aggregated non-streaming result."""
    log = logger.bind(request_id=request_id, user_id=user.id)
    rate_limiter = RateLimiter(db)
    
    model, is_blocked = rate_limiter.select_model_for_user(user, task_type=request.scene_type)
    if is_blocked:
        return {
            "success": False,
            "error": {
                "code": ErrorCode.RATE_LIMIT_EXCEEDED,
                "message": "请求被风控，请稍后再试"
            }
        }
    
    try:
        rate_limiter.check_limit(user)
    except RateLimitExceeded as e:
        return {
            "success": False,
            "error": {
                "code": ErrorCode.RATE_LIMIT_EXCEEDED,
                "message": e.message
            }
        }
    
    total_input_tokens = 0
    total_output_tokens = 0
    full_content_parts = []
    
    for chunk in stream_chat_response(messages, model, request_id=request_id):
        if chunk.get("error"):
            log.error("AI sync chat error | error={}", chunk.get("error"))
            return {
                "success": False,
                "error": chunk["error"]
            }
        
        if isinstance(chunk.get("content"), str):
            full_content_parts.append(chunk["content"])
        
        if chunk.get("done"):
            if chunk.get("usage"):
                total_input_tokens = chunk["usage"]["input_tokens"]
                total_output_tokens = chunk["usage"]["output_tokens"]
                
                rate_limiter.log_ai_call(
                    user_id=user.id,
                    task_type=f"chat_{request.scene_type}",
                    model_name=model,
                    prompt_tokens=total_input_tokens,
                    completion_tokens=total_output_tokens,
                    status="success",
                    persona_type=request.persona
                )
            break
    
    full_content = "".join(full_content_parts)
    current_usage = rate_limiter.get_current_usage(user)
    
    if user.is_pro:
        calls_remaining = -1
    elif current_usage:
        calls_remaining = max(0, settings.ai_monthly_call_limit_free - current_usage["calls_used"])
    else:
        calls_remaining = settings.ai_monthly_call_limit_free
    
    log.info(
        "AI sync chat done | model={} input_tokens={} output_tokens={} output_len={} output_preview={}",
        model,
        total_input_tokens,
        total_output_tokens,
        len(full_content),
        _truncate_text(full_content, 800),
    )
    
    return {
        "success": True,
        "data": ChatResponse(
            answer=full_content,
            usage_count=calls_remaining,
        ).dict()
    }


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
    request_id = uuid.uuid4().hex[:12]
    log = logger.bind(request_id=request_id, user_id=user.id)
    log.info(
        "AI chat request | device_user_id={} scene_type={} persona={} is_pro={}",
        request.user_id,
        request.scene_type,
        request.persona,
        request.is_pro,
    )
    # Update user's Pro status if provided
    if request.is_pro != user.is_pro:
        user.is_pro = request.is_pro
        db.commit()
    
    # Build messages for the model (with URL content fetching)
    messages = await build_chat_messages_async(request)
    log.debug(
        "AI chat messages built | messages={}",
        _messages_for_log(messages, content_limit=2000),
    )
    
    return StreamingResponse(
        stream_with_rate_limit(user, db, request, messages, request_id=request_id),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )


@router.post("/chat/sync")
async def chat_sync(
    request: ChatRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """Non-streaming chat endpoint for clients/networks that cannot consume SSE reliably."""
    request_id = uuid.uuid4().hex[:12]
    log = logger.bind(request_id=request_id, user_id=user.id)
    log.info(
        "AI sync chat request | device_user_id={} scene_type={} persona={} is_pro={}",
        request.user_id,
        request.scene_type,
        request.persona,
        request.is_pro,
    )
    
    if request.is_pro != user.is_pro:
        user.is_pro = request.is_pro
        db.commit()
    
    messages = await build_chat_messages_async(request)
    log.debug(
        "AI sync chat messages built | messages={}",
        _messages_for_log(messages, content_limit=2000),
    )
    
    result = await run_chat_with_rate_limit_sync(user, db, request, messages, request_id=request_id)
    if result["success"]:
        return APIResponse.ok(result["data"])
    
    err = result["error"]
    return APIResponse.fail(
        code=err.get("code", "INTERNAL_ERROR"),
        message=err.get("message", "未知错误"),
    )


@router.get("/chat/usage")
async def get_chat_usage(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """Get current user's chat usage information."""
    from app.schemas.chat import UsageInfo
    
    rate_limiter = RateLimiter(db)
    usage = rate_limiter.get_current_usage(user)
    
    # Pro 用户显示无限次数，免费用户显示实际剩余
    if user.is_pro:
        usage_info = UsageInfo(
            calls_used=usage["calls_used"] if usage else 0,
            calls_limit=-1,  # -1 表示无限
            calls_remaining=-1,  # -1 表示无限
            is_pro=True
        )
    elif usage:
        calls_limit = settings.ai_monthly_call_limit_free
        usage_info = UsageInfo(
            calls_used=usage["calls_used"],
            calls_limit=calls_limit,
            calls_remaining=max(0, calls_limit - usage["calls_used"]),
            is_pro=False
        )
    else:
        # Default for new free users
        calls_limit = settings.ai_monthly_call_limit_free
        usage_info = UsageInfo(
            calls_used=0,
            calls_limit=calls_limit,
            calls_remaining=calls_limit,
            is_pro=False
        )
    
    return APIResponse.ok(usage_info.dict())
