"""
Chat API endpoints for AI job assistant with streaming support.
"""
import asyncio
import json
import re
import uuid
from typing import Generator, Optional
from fastapi import APIRouter, Depends, Request
from fastapi.encoders import jsonable_encoder
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session
from loguru import logger

from app.database import SessionLocal, get_db
from app.models.user import User
from app.api.dependencies import get_current_user
from app.services.rate_limiter import RateLimiter, RateLimitExceeded
from app.schemas.common import ErrorCode
from app.schemas.chat import ChatRequest, ChatResponse
from app.schemas.common import APIResponse
from app.config import get_settings
from app.services.url_fetcher import fetch_jd_from_url, detect_job_site, URLFetchError
from app.services.prompts import (
    PERSONA_PROMPT_CONFIG,
    build_persona_system_prompt,
    normalize_stage_label,
    stage_strategy_hint as persona_stage_strategy_hint,
)
from app.services.agent.orchestrator import AgentOrchestrator, IntentRouter, render_agent_prompt_context
from app.services.agent.response_composer import deterministic_job_recommendation_answer
from app.services.agent.memory_service import MemoryService
from app.services.membership_policy import is_user_pro

from app.services.qwen_compatible_client import (
    QwenCompatibleClient,
    QwenCompatibleClientError,
)

settings = get_settings()
qwen_client = QwenCompatibleClient(settings.dashscope_api_key)

router = APIRouter(prefix="/ai", tags=["Chat"])


# Base system prompt - 禁止使用 Markdown，使用纯文本格式
AI_ASSISTANT_BASE_PROMPT = """你是 JobPal 的 AI 求职助手，帮助用户优化简历、分析职位、准备面试、比较 Offer。

【重要格式要求】
- 不要使用任何 Markdown 格式（如 **粗体**、# 标题、|表格|、```代码块``` 等）
- 使用纯文本格式，用【】表示标题，用数字列表（1. 2. 3.）表示要点
- 分数格式：直接写"78分"或"78/100分"，不要加任何符号包裹
- 回复简洁有条理，控制在 800 字以内

【阶段一交互规则】
- 先判断用户是在提问，还是在给你下达任务
- 用户在下达任务时，优先给结果、动作或下一步，不要先输出大段背景
- 引导类回复默认尽量控制在 15 字以内；确认类回复尽量控制在 30 字以内
- 如果缺少信息，只追问 1 个关键问题；不要一口气追问多个字段
- 如果系统上下文里已经给出岗位、城市、简历、阶段等信息，不要重复追问
- 结果类优先给简短结论；不要用冗长铺垫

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


def get_system_prompt_with_persona(persona_type: str = None, persona_prompt: str = None) -> str:
    """Get the system prompt with optional persona customization."""
    # Backward compatibility for legacy call pattern: get_system_prompt_with_persona(custom_prompt)
    if persona_type and persona_type not in PERSONA_PROMPT_CONFIG and persona_prompt is None:
        persona_prompt = persona_type
        persona_type = None
    return build_persona_system_prompt(persona_type=persona_type, persona_prompt=persona_prompt)


def create_sse_message(data: dict, event: str = "message") -> str:
    """Create SSE formatted message."""
    return f"event: {event}\ndata: {json.dumps(jsonable_encoder(data), ensure_ascii=False)}\n\n"


def create_agent_progress_message(
    action: str,
    description: str,
    step: int = 0,
    status: str = "running",
    intent: Optional[str] = None,
) -> str:
    """Create a Jojo agent progress SSE message."""
    return create_sse_message({
        "agent_step": {
            "step": step,
            "action": action,
            "description": description,
            "status": status,
        },
        "intent": intent,
    }, "agent_progress")


def extract_job_urls(text: str) -> list:
    """从文本中提取职位链接"""
    full_urls = []
    for match in re.finditer(r'https?://[^\s<>"\']+', text):
        url = match.group(0)
        if detect_job_site(url):
            full_urls.append(url)
    return full_urls


def render_context_summary(context_summary: Optional[str]) -> str:
    """将前端传来的 JSON 上下文摘要压缩成更容易被模型执行的纯文本提示。"""
    if not context_summary:
        return ""

    try:
        payload = json.loads(context_summary)
    except json.JSONDecodeError:
        trimmed = context_summary.strip()
        if not trimmed:
            return ""
        return f"【用户上下文摘要】\n{trimmed[:2000]}"

    lines = []
    profile = payload.get("profile") or {}
    job_intent = profile.get("jobIntent") or {}
    cities = [city for city in (job_intent.get("cities") or []) if city]

    if profile.get("userStage"):
        raw_stage = profile["userStage"]
        normalized_stage = normalize_stage_label(raw_stage)
        if normalized_stage and normalized_stage != raw_stage:
            lines.append(f"- 当前求职阶段：{raw_stage}（{normalized_stage}）")
        else:
            lines.append(f"- 当前求职阶段：{raw_stage}")
        strategy = stage_strategy_hint(profile["userStage"])
        if strategy:
            lines.append(f"- 当前阶段优先策略：{strategy}")

    if profile.get("responseStyle"):
        lines.append(f"- 回复风格偏好：{profile['responseStyle']}")

    if profile.get("preferredPersona"):
        lines.append(f"- 当前人格偏好：{profile['preferredPersona']}")

    job_intent_parts = []
    if job_intent.get("position"):
        job_intent_parts.append(f"目标岗位={job_intent['position']}")
    if cities:
        job_intent_parts.append(f"目标城市={','.join(cities)}")
    if job_intent.get("salaryMin") or job_intent.get("salaryMax"):
        salary_min = job_intent.get("salaryMin") or 0
        salary_max = job_intent.get("salaryMax") or 0
        job_intent_parts.append(f"期望薪资={salary_min}-{salary_max}K")
    if job_intent.get("workType"):
        job_intent_parts.append(f"工作类型={job_intent['workType']}")
    if job_intent.get("remoteAcceptable"):
        job_intent_parts.append("接受远程")
    if job_intent_parts:
        lines.append("- 已知求职意向：" + "；".join(job_intent_parts))
        lines.append("- 已知求职意向除非用户主动修改，否则不要重复追问。")

    recent_search = payload.get("recentSearch") or {}
    if recent_search.get("query"):
        recent_search_parts = [f"query={recent_search['query']}"]
        if recent_search.get("city"):
            recent_search_parts.append(f"city={recent_search['city']}")
        if recent_search.get("remote"):
            recent_search_parts.append("remote=1")
        if recent_search.get("resultCount") is not None:
            recent_search_parts.append(f"result_count={recent_search['resultCount']}")
        lines.append("- 最近一次搜索：" + "；".join(recent_search_parts))

    mentioned_hints = payload.get("mentionedHints") or {}
    hint_parts = []
    if mentioned_hints.get("position"):
        hint_parts.append(f"最近提到岗位={mentioned_hints['position']}")
    if mentioned_hints.get("city"):
        hint_parts.append(f"最近提到城市={mentioned_hints['city']}")
    if hint_parts:
        lines.append("- 最近提到的偏好：" + "；".join(hint_parts))

    if payload.get("defaultResume"):
        default_resume = payload["defaultResume"]
        lines.append(f"- 已有默认简历：{default_resume.get('name', '未命名简历')}")

    upcoming_interviews = payload.get("upcomingInterviews") or []
    if upcoming_interviews:
        interview = upcoming_interviews[0]
        lines.append(
            "- 最近面试："
            f"{interview.get('companyName', '未知公司')} / {interview.get('position', '未知岗位')} / {interview.get('date', '未知时间')}"
        )

    jobs_by_status = payload.get("jobsByStatus") or {}
    if jobs_by_status:
        lines.append(f"- 当前求职状态统计：{jobs_by_status}")

    if not lines:
        return ""

    return "【用户上下文摘要】\n" + "\n".join(lines) + "\n【使用要求】\n- 优先利用已知上下文，避免重复追问。\n- 缺信息时一次只追问 1 个关键字段。\n- 若用户是在下任务，先执行或给下一步。"


def stage_strategy_hint(stage: Optional[str]) -> str:
    return persona_stage_strategy_hint(stage)


def build_scene_context(scene_type: str) -> str:
    scene_prompts = {
        "resume_optimize": "用户希望优化简历。优先给可执行修改建议，不要空泛鼓励。",
        "job_analysis": "用户希望分析职位/JD。优先输出匹配判断、关键要求和下一步建议。",
        "interview_prep": "用户希望准备面试。优先给高频问题、回答框架和准备重点。",
        "interview_summary": "用户希望总结面试。优先提炼亮点、问题和改进建议。",
        "offer_compare": "用户希望比较多个 Offer。优先比较关键维度并给判断建议。"
    }
    prompt = scene_prompts.get(scene_type)
    if not prompt:
        return ""
    return f"【当前场景】\n- {prompt}"


async def build_chat_messages_async(
    request: ChatRequest,
    user: Optional[User] = None,
    db: Optional[Session] = None,
    agent_trace: Optional[dict] = None,
) -> list:
    """Build message list for the AI model."""
    # Get system prompt with persona customization
    system_prompt = get_system_prompt_with_persona(request.persona, request.persona_prompt)

    messages = [
        {"role": "system", "content": system_prompt}
    ]

    context_intro = render_context_summary(request.context_summary)
    if context_intro:
        messages.append({"role": "system", "content": context_intro})

    scene_context = build_scene_context(request.scene_type)
    if scene_context:
        messages.append({"role": "system", "content": scene_context})

    agent_context = render_agent_prompt_context(agent_trace or {})
    if agent_context:
        messages.append({"role": "system", "content": agent_context})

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

    messages.append({
        "role": "user",
        "content": f"{user_message}{fetched_content}"
    })

    return messages


def _truncate_text(text: Optional[str], limit: int = 2000) -> Optional[str]:
    if text is None:
        return None
    if len(text) <= limit:
        return text
    return text[:limit] + f"... [truncated, len={len(text)}]"


ACTION_BLOCK_START = "<<<ACTION:"
ACTION_BLOCK_END = "<<<END_ACTION>>>"


def strip_agent_action_blocks(text: str) -> str:
    if not text:
        return text
    cleaned = re.sub(r"<<<ACTION:[\s\S]*?<<<END_ACTION>>>", "", text)
    cleaned = re.sub(r"<<<ACTION:[\s\S]*$", "", cleaned)
    return re.sub(r"\n{3,}", "\n\n", cleaned).strip()


def _usage_remaining(rate_limiter: RateLimiter, user: User) -> int:
    current_usage = rate_limiter.get_current_usage(user)
    if is_user_pro(user):
        return -1
    if current_usage:
        return max(0, settings.ai_monthly_call_limit_free - current_usage["calls_used"])
    return settings.ai_monthly_call_limit_free


def _friendly_rate_limit_message(exc: RateLimitExceeded) -> str:
    if exc.limit_type == "calls":
        return "本月免费 JOJO AI 额度已用完，升级 Pro 后可继续使用。"
    if exc.limit_type == "cost":
        return "本月 AI 使用额度已达上限，请稍后再试或升级 Pro。"
    return exc.message or "请求过于频繁，请稍后再试。"


def _check_chat_limit_before_setup(
    user: User,
    db: Session,
    request: ChatRequest,
) -> Optional[dict]:
    rate_limiter = RateLimiter(db)
    _model, is_blocked = rate_limiter.select_model_for_user(user, task_type=request.scene_type)
    if is_blocked:
        return {
            "code": ErrorCode.RATE_LIMIT_EXCEEDED,
            "message": "请求被风控，请稍后再试",
        }
    try:
        rate_limiter.check_limit(user)
    except RateLimitExceeded as exc:
        return {
            "code": ErrorCode.RATE_LIMIT_EXCEEDED,
            "message": _friendly_rate_limit_message(exc),
        }
    return None


class AgentActionBlockFilter:
    """Incrementally remove internal action blocks from streamed model output."""

    def __init__(self) -> None:
        self.buffer = ""
        self.inside_action = False

    def feed(self, chunk: str) -> str:
        if not chunk:
            return ""
        self.buffer += chunk
        output = []
        start_keep = len(ACTION_BLOCK_START) - 1
        end_keep = len(ACTION_BLOCK_END) - 1

        while self.buffer:
            if self.inside_action:
                end_index = self.buffer.find(ACTION_BLOCK_END)
                if end_index < 0:
                    self.buffer = self.buffer[-end_keep:] if len(self.buffer) > end_keep else self.buffer
                    return "".join(output)
                self.buffer = self.buffer[end_index + len(ACTION_BLOCK_END):]
                self.inside_action = False
                continue

            start_index = self.buffer.find(ACTION_BLOCK_START)
            if start_index < 0:
                if len(self.buffer) <= start_keep:
                    return "".join(output)
                output.append(self.buffer[:-start_keep])
                self.buffer = self.buffer[-start_keep:]
                return "".join(output)

            output.append(self.buffer[:start_index])
            self.buffer = self.buffer[start_index + len(ACTION_BLOCK_START):]
            self.inside_action = True

        return "".join(output)

    def flush(self) -> str:
        if self.inside_action:
            self.buffer = ""
            self.inside_action = False
            return ""
        tail = self.buffer
        self.buffer = ""
        return tail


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
    enable_thinking: bool = False,
    request_id: Optional[str] = None
) -> Generator[dict, None, None]:
    """Stream chat response from AI model."""
    try:
        log = logger.bind(request_id=request_id) if request_id else logger
        log.info(
            "AI chat compatible stream start | model={} timeout={} max_tokens={} enable_thinking={} messages_count={}",
            model,
            timeout,
            max_tokens,
            enable_thinking,
            len(messages) if messages else 0,
        )
        responses = qwen_client.stream_chat(
            model=model,
            messages=messages,
            temperature=0.7,
            max_tokens=max_tokens,  # 增加输出 token 限制，防止截断
            enable_thinking=enable_thinking,
            timeout=timeout
        )
        
        for response in responses:
            if not response.get("error"):
                content = response.get("content", "")

                log.debug(
                    "AI stream chunk | status=200 done={} content_len={} content_preview={}",
                    response.get("done"),
                    len(content) if isinstance(content, str) else None,
                    _truncate_text(content, 300) if isinstance(content, str) else None,
                )

                yield {
                    "content": content,
                    "done": response.get("done", False),
                    "truncated": response.get("truncated", False),
                    "usage": response.get("usage")
                }
            else:
                log.warning(
                    "AI stream error chunk | error={}",
                    response.get("error"),
                )
                yield {
                    "content": "",
                    "done": True,
                    "error": response.get("error")
                }
                break
    except QwenCompatibleClientError as e:
        log = logger.bind(request_id=request_id) if request_id else logger
        log.warning(
            "AI stream compatible API error | status_code={} code={} message={}",
            e.status_code,
            e.code,
            e.message,
        )
        yield {
            "content": "",
            "done": True,
            "error": {
                "code": e.code,
                "message": e.message
            }
        }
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


def _reinforce_agent_memories_from_answer(
    db: Session,
    user: User,
    agent_trace: Optional[dict],
    answer: str,
    request_id: Optional[str] = None,
) -> None:
    if not agent_trace or not answer:
        return
    memories = agent_trace.get("retrieved_memories") or []
    if not memories:
        return
    log = logger.bind(request_id=request_id, user_id=user.id)
    try:
        service = MemoryService(db)
        citation_trace = agent_trace.get("memory_citation_trace") or service.infer_memory_citation_trace(
            memories,
            answer,
        )
        agent_trace["memory_citation_trace"] = citation_trace
        agent_trace["memory_citations"] = citation_trace.get("used_memory_ids") or []
        reinforced = service.reinforce_memories_from_answer(
            user,
            memories,
            answer,
            reason="jojo_answer_referenced_memory",
            cited_memory_ids=agent_trace.get("memory_citations") or agent_trace.get("cited_memory_ids") or [],
            require_citation_trace=True,
        )
        if reinforced:
            agent_trace["reinforced_memories"] = [
                {
                    "memory_id": item.get("memory_id"),
                    "hits": item.get("reinforcement_hits") or [],
                }
                for item in reinforced
            ]
            log.info("Jojo memory reinforced from answer | count={}", len(reinforced))
    except Exception:
        log.exception("Jojo memory answer reinforcement failed")


async def stream_with_rate_limit(
    user: User,
    db: Session,
    request: ChatRequest,
    messages: list,
    request_id: Optional[str] = None,
    agent_trace: Optional[dict] = None,
):
    """Wrapper to handle rate limiting and usage tracking for chat streaming."""
    log = logger.bind(request_id=request_id, user_id=user.id)
    rate_limiter = RateLimiter(db)
    
    # 静默选择模型（Pro 用户根据成本/频率自动降级）
    model, is_blocked = rate_limiter.select_model_for_user(user, task_type=request.scene_type)
    user_is_pro = is_user_pro(user)
    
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
    
    log.info(f"Selected model: {model} for {'pro' if user_is_pro else 'free'} user")
    
    # Check rate limit first (for free users)
    try:
        rate_limiter.check_limit(user)
    except RateLimitExceeded as e:
        yield create_sse_message({
            "error": {
                "code": ErrorCode.RATE_LIMIT_EXCEEDED,
                "message": _friendly_rate_limit_message(e)
            }
        }, "error")
        return
    
    # Stream the response
    total_input_tokens = 0
    total_output_tokens = 0
    done_sent = False  # 确保只发送一次 done 事件
    full_content_parts = []
    action_filter = AgentActionBlockFilter()
    
    try:
        if agent_trace:
            for step in agent_trace.get("plan") or []:
                yield create_sse_message({
                    "agent_step": step,
                    "intent": (agent_trace.get("intent") or {}).get("intent"),
                }, "agent_progress")
            if agent_trace.get("evidence"):
                yield create_sse_message({
                    "agent_evidence": agent_trace.get("evidence", [])[:6],
                }, "agent_evidence")

        if request.agent_mode:
            yield create_agent_progress_message(
                "compose_answer",
                "jojo 正在生成答案",
                step=98,
                status="running",
                intent=(agent_trace.get("intent") or {}).get("intent") if agent_trace else None,
            )

        deterministic_answer = deterministic_job_recommendation_answer(agent_trace or {})
        if deterministic_answer:
            _reinforce_agent_memories_from_answer(db, user, agent_trace, deterministic_answer, request_id=request_id)
            log.info(
                "AI chat deterministic job recommendation answer | output_len={} output_preview={}",
                len(deterministic_answer),
                _truncate_text(deterministic_answer, 800),
            )
            yield create_sse_message({
                "content": deterministic_answer,
                "done": False,
                "truncated": False,
            })
            yield create_sse_message({
                "done": True,
                "usage_count": _usage_remaining(rate_limiter, user),
                "agent_trace": agent_trace,
                "usage": {
                    "input_tokens": 0,
                    "output_tokens": 0,
                },
            }, "done")
            done_sent = True
            return

        for chunk in stream_chat_response(messages, model, request_id=request_id):
            if chunk.get("error"):
                log.error("AI stream returned error | error={}", chunk.get("error"))
                yield create_sse_message(chunk, "error")
                done_sent = True  # 错误也算结束
                break
            
            # 直接发送原始内容（AI 已被告知使用纯文本格式，无需转换）
            if chunk.get("content"):
                if isinstance(chunk.get("content"), str):
                    cleaned_content = action_filter.feed(chunk["content"])
                    if cleaned_content:
                        full_content_parts.append(cleaned_content)
                        yield create_sse_message({
                            "content": cleaned_content,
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
                
                trailing_content = action_filter.flush()
                if trailing_content:
                    full_content_parts.append(trailing_content)
                    yield create_sse_message({
                        "content": trailing_content,
                        "done": False,
                        "truncated": False
                    })

                # Send done event with usage info
                full_content = strip_agent_action_blocks("".join(full_content_parts))
                _reinforce_agent_memories_from_answer(db, user, agent_trace, full_content, request_id=request_id)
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
                    "usage_count": _usage_remaining(rate_limiter, user),  # 返回剩余次数，不是已使用次数
                    "agent_trace": agent_trace,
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
            trailing_content = action_filter.flush()
            if trailing_content:
                full_content_parts.append(trailing_content)
                yield create_sse_message({
                    "content": trailing_content,
                    "done": False,
                    "truncated": False
                })
            full_content = strip_agent_action_blocks("".join(full_content_parts))
            _reinforce_agent_memories_from_answer(db, user, agent_trace, full_content, request_id=request_id)
            
            yield create_sse_message({
                "done": True,
                "usage_count": _usage_remaining(rate_limiter, user),  # 返回剩余次数
                "agent_trace": agent_trace,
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
    request_id: Optional[str] = None,
    agent_trace: Optional[dict] = None,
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
                "message": _friendly_rate_limit_message(e)
            }
        }
    
    total_input_tokens = 0
    total_output_tokens = 0
    full_content_parts = []
    action_filter = AgentActionBlockFilter()

    deterministic_answer = deterministic_job_recommendation_answer(agent_trace or {})
    if deterministic_answer:
        _reinforce_agent_memories_from_answer(db, user, agent_trace, deterministic_answer, request_id=request_id)
        log.info(
            "AI sync deterministic job recommendation answer | output_len={} output_preview={}",
            len(deterministic_answer),
            _truncate_text(deterministic_answer, 800),
        )
        return {
            "success": True,
            "data": ChatResponse(
                answer=deterministic_answer,
                usage_count=_usage_remaining(rate_limiter, user),
                agent_trace=agent_trace,
            ).dict()
        }
    
    for chunk in stream_chat_response(messages, model, request_id=request_id):
        if chunk.get("error"):
            log.error("AI sync chat error | error={}", chunk.get("error"))
            return {
                "success": False,
                "error": chunk["error"]
            }
        
        if isinstance(chunk.get("content"), str):
            cleaned_content = action_filter.feed(chunk["content"])
            if cleaned_content:
                full_content_parts.append(cleaned_content)
        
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
    
    trailing_content = action_filter.flush()
    if trailing_content:
        full_content_parts.append(trailing_content)
    full_content = strip_agent_action_blocks("".join(full_content_parts))
    _reinforce_agent_memories_from_answer(db, user, agent_trace, full_content, request_id=request_id)
    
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
            usage_count=_usage_remaining(rate_limiter, user),
            agent_trace=agent_trace,
        ).dict()
    }


async def stream_chat_with_agent_setup(
    user_id: int,
    request: ChatRequest,
    request_id: Optional[str] = None,
):
    """Start the SSE response before Jojo finishes loading agent context."""
    log = logger.bind(request_id=request_id, user_id=user_id)
    db = SessionLocal()
    try:
        agent_trace = None
        try:
            user = db.query(User).filter(User.id == user_id).first()
            if not user:
                yield create_sse_message({
                    "error": {
                        "code": "USER_NOT_FOUND",
                        "message": "用户不存在，请重新登录",
                    }
                }, "error")
                return

            limit_error = _check_chat_limit_before_setup(user, db, request)
            if limit_error:
                yield create_sse_message({"error": limit_error}, "error")
                return

            lightweight_chat = request.agent_mode and IntentRouter.is_lightweight_chat(request)
            if request.agent_mode and lightweight_chat:
                agent_trace = AgentOrchestrator(db).run(user, request)
            elif request.agent_mode:
                yield create_agent_progress_message(
                    "load_context",
                    "jojo 正在获取简历、职业档案和投递记录",
                    step=1,
                )
                await asyncio.sleep(0.01)
                yield create_agent_progress_message(
                    "retrieve_evidence",
                    "jojo 正在检索长期记忆和岗位依据",
                    step=2,
                )
                await asyncio.sleep(0.01)
                yield create_agent_progress_message(
                    "execute_tools",
                    "jojo 正在核对简历亮点、技能差距和岗位信息",
                    step=3,
                )
                await asyncio.sleep(0.01)
                agent_trace = AgentOrchestrator(db).run(user, request)

            # Build messages for the model (with URL content fetching).
            messages = await build_chat_messages_async(
                request,
                user=user,
                db=db,
                agent_trace=agent_trace,
            )
            log.debug(
                "AI chat messages built | messages={}",
                _messages_for_log(messages, content_limit=2000),
            )
        except Exception:
            log.exception("Chat setup error")
            yield create_sse_message({
                "error": {
                    "code": "INTERNAL_ERROR",
                    "message": "jojo 准备上下文失败，请稍后重试",
                }
            }, "error")
            return

        async for event in stream_with_rate_limit(
            user,
            db,
            request,
            messages,
            request_id=request_id,
            agent_trace=agent_trace,
        ):
            yield event
    finally:
        db.close()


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
    user_id = user.id
    log = logger.bind(request_id=request_id, user_id=user_id)
    log.info(
        "AI chat request | device_user_id={} scene_type={} persona={} is_pro={}",
        request.user_id,
        request.scene_type,
        request.persona,
        request.is_pro,
    )
    return StreamingResponse(
        stream_chat_with_agent_setup(user_id, request, request_id=request_id),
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
    
    limit_error = _check_chat_limit_before_setup(user, db, request)
    if limit_error:
        return APIResponse.fail(
            code=limit_error["code"],
            message=limit_error["message"],
        )

    agent_trace = None
    if request.agent_mode:
        agent_trace = AgentOrchestrator(db).run(user, request)

    messages = await build_chat_messages_async(request, user=user, db=db, agent_trace=agent_trace)
    log.debug(
        "AI sync chat messages built | messages={}",
        _messages_for_log(messages, content_limit=2000),
    )
    
    result = await run_chat_with_rate_limit_sync(user, db, request, messages, request_id=request_id, agent_trace=agent_trace)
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
    user_is_pro = is_user_pro(user)
    if user_is_pro:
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
