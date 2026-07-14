"""
Agent memory APIs for JobPal Career Agent.
"""
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database import get_db
from app.models.user import User
from app.schemas.chat import ChatMessage, ChatRequest
from app.schemas.common import APIResponse, ErrorCode
from app.services.agent.intent_router import IntentRouter
from app.services.agent.memory_eval_service import MemoryEvalService
from app.services.agent.memory_service import MemoryService


router = APIRouter(prefix="/agent/memory", tags=["Agent Memory"])


class MemoryPayload(BaseModel):
    memory_type: Optional[str] = Field(None, description="profile/preference/goal/skill/task/explicit")
    type: Optional[str] = Field(None, description="Alias of memory_type")
    key: str
    value: Any
    source: Optional[str] = None
    confidence: float = 0.9
    priority: str = "medium"
    visibility: str = "user_visible"
    status: str = "active"
    scope: str = "career"
    source_refs: Optional[List[Any]] = None
    source_event_ids: Optional[List[str]] = None
    summary: Optional[str] = None
    keywords: Optional[List[str]] = None
    tags: Optional[List[str]] = None
    importance: Optional[float] = None
    memory_strength: Optional[float] = None
    retention_policy: Optional[str] = None
    valid_until: Optional[str] = None
    canonical_field: Optional[str] = None
    supersedes_memory_id: Optional[str] = None
    memory_level: Optional[str] = None
    lifecycle_state: Optional[str] = None
    parent_memory_id: Optional[str] = None
    version_group_id: Optional[str] = None
    applies_to_recommendations: bool = True
    metadata: Optional[Dict[str, Any]] = None


class MemoryUpdatePayload(BaseModel):
    memory_type: Optional[str] = None
    key: Optional[str] = None
    value: Optional[Any] = None
    confidence: Optional[float] = None
    priority: Optional[str] = None
    visibility: Optional[str] = None
    status: Optional[str] = None
    scope: Optional[str] = None
    source_refs: Optional[List[Any]] = None
    source_event_ids: Optional[List[str]] = None
    summary: Optional[str] = None
    keywords: Optional[List[str]] = None
    tags: Optional[List[str]] = None
    importance: Optional[float] = None
    memory_strength: Optional[float] = None
    retention_policy: Optional[str] = None
    valid_until: Optional[str] = None
    canonical_field: Optional[str] = None
    supersedes_memory_id: Optional[str] = None
    memory_level: Optional[str] = None
    lifecycle_state: Optional[str] = None
    parent_memory_id: Optional[str] = None
    version: Optional[int] = None
    version_group_id: Optional[str] = None
    applies_to_recommendations: Optional[bool] = None
    metadata: Optional[Dict[str, Any]] = None


class MemorySearchPayload(BaseModel):
    query: str = ""
    intent: str = "general_qa"
    limit: int = 8
    scopes: Optional[List[str]] = None
    include_candidates: bool = False
    reinforce: bool = False


class MemoryExtractPayload(BaseModel):
    user_id: Optional[str] = None
    conversation_id: Optional[str] = None
    messages: List[ChatMessage] = Field(default_factory=list)
    latest_message: Optional[str] = None
    intent: Optional[str] = None


class MemoryEventPayload(BaseModel):
    event_id: Optional[str] = None
    idempotency_key: Optional[str] = None
    client_event_id: Optional[str] = None
    event_type: str = Field(..., description="job_search/job_viewed/job_saved/job_not_interested/resume_optimized/etc")
    session_id: Optional[str] = None
    correlation_id: Optional[str] = None
    schema_version: Optional[int] = None
    subject_type: Optional[str] = None
    subject_id: Optional[str] = None
    source: Optional[str] = Field("client", description="ios/web/backend")
    text: Optional[str] = None
    payload: Optional[Dict[str, Any]] = None
    occurred_at: Optional[str] = None
    privacy_level: Optional[str] = None
    retention_policy: Optional[str] = None
    importance: Optional[float] = None
    promote: bool = True


class MemoryContextPayload(BaseModel):
    query: str = ""
    intent: str = "general_qa"
    limit: int = 8
    scopes: Optional[List[str]] = None
    include_candidates: bool = True
    budget_tokens: Optional[int] = Field(None, description="Working-context memory token budget")
    page_cursor: Optional[str] = Field(None, description="Cursor returned by the previous memory context plan")
    reinforce: bool = Field(False, description="Whether this read should reinforce selected memories")


class MemorySyncPayload(BaseModel):
    query: str = ""
    intent: str = "general_qa"
    limit: int = 8
    budget_tokens: Optional[int] = 900
    page_cursor: Optional[str] = None
    include_candidates: bool = True
    refresh_portrait: bool = False
    reinforce: bool = False
    lightweight: bool = Field(False, description="Skip vector/ranking work for UI-only sync previews")


class MemoryCommandPayload(BaseModel):
    text: str


class MemoryMergeAnonymousPayload(BaseModel):
    anonymous_user_id: str


class MemoryMaintenancePayload(BaseModel):
    include_all_users: bool = False
    batch_size: int = 100
    cursor_user_id: Optional[int] = None


class MemoryPurgePayload(BaseModel):
    include_source_events: bool = False


@router.get("/list")
async def list_user_memories(
    include_candidates: bool = True,
    include_archived: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    if include_archived:
        statuses = service.USER_VISIBLE_STATUSES
    else:
        statuses = ("active", "candidate") if include_candidates else ("active",)
    return APIResponse.ok({"memories": service.list_user_memories(user, statuses=statuses)})


@router.post("/create")
async def create_memory(
    payload: MemoryPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    return APIResponse.ok({"memory": service.create_memory(user, payload.dict(exclude_none=True))})


@router.post("/search")
async def search_memory(
    payload: MemorySearchPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    memories = service.search_memory(
        user,
        payload.query,
        payload.intent,
        limit=payload.limit,
        scopes=payload.scopes,
        include_candidates=payload.include_candidates,
        reinforce=payload.reinforce,
    )
    return APIResponse.ok({
        "memories": memories,
        "summary": service.generate_memory_summary(memories),
    })


@router.post("/events")
async def record_memory_event(
    payload: MemoryEventPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    result = service.record_event(user, payload.dict(exclude_none=True), promote=payload.promote)
    return APIResponse.ok(result)


@router.get("/events")
async def list_memory_events(
    event_type: Optional[str] = None,
    limit: int = 50,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    return APIResponse.ok({"events": service.list_user_events(user, event_type=event_type, limit=limit)})


@router.get("/episodes")
async def list_memory_episodes(
    status: Optional[str] = None,
    episode_type: Optional[str] = None,
    limit: int = 50,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    return APIResponse.ok({
        "episodes": service.list_user_episodes(user, status=status, episode_type=episode_type, limit=limit)
    })


@router.post("/episodes/build")
async def build_memory_episodes(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    result = service.run_maintenance(user)
    return APIResponse.ok(result)


@router.get("/audit")
async def list_memory_audit(
    memory_id: Optional[str] = None,
    limit: int = 50,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return APIResponse.ok({"audit": MemoryService(db).list_audit_logs(user, limit=limit, memory_id=memory_id)})


@router.get("/portrait")
async def get_career_portrait(
    refresh: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    portrait = service.consolidate_career_portrait(user) if refresh else service._active_career_portrait(user)
    return APIResponse.ok({"career_portrait": portrait})


@router.post("/context")
async def get_memory_context(
    payload: MemoryContextPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    return APIResponse.ok(service.plan_memory_context(
        user,
        payload.query,
        payload.intent,
        limit=payload.limit,
        scopes=payload.scopes,
        include_candidates=payload.include_candidates,
        budget_tokens=payload.budget_tokens,
        page_cursor=payload.page_cursor,
        reinforce=payload.reinforce,
    ))


@router.post("/sync")
async def sync_memory_authority(
    payload: MemorySyncPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    portrait = service.consolidate_career_portrait(user) if payload.refresh_portrait else service._active_career_portrait(user)
    context = (
        {
            "intent": payload.intent,
            "scopes": service._intent_scopes(payload.intent),
            "budget_tokens": payload.budget_tokens,
            "used_tokens": 0,
            "selected_reason": [],
            "omitted_count": 0,
            "next_page_cursor": None,
            "warnings": [{
                "code": "lightweight_sync",
                "message": "UI preview skipped vector ranking and prompt assembly.",
            }],
            "reinforced": False,
            "retrieval_page": {"cursor": payload.page_cursor, "offset": 0, "limit": payload.limit},
            "working_context": service.build_working_context(user, query=payload.query, intent=payload.intent),
            "retrieved_memories": [],
            "candidate_memories": [],
            "prompt_sections": {},
            "injection_order": [],
        }
        if payload.lightweight
        else service.plan_memory_context(
            user,
            payload.query,
            payload.intent,
            limit=payload.limit,
            include_candidates=payload.include_candidates,
            budget_tokens=payload.budget_tokens,
            page_cursor=payload.page_cursor,
            reinforce=payload.reinforce,
        )
    )
    statuses = ("active", "candidate") if payload.include_candidates else ("active",)
    return APIResponse.ok({
        "authority": "backend",
        "long_term_memory_authority": "backend",
        "client_cache_policy": {
            "ios": "short_term_session_cache_only",
            "web": "short_term_session_cache_only",
            "writes": "record events through /agent/memory/events; durable notes are owned by backend policy",
        },
        "memory_control_schema": {
            "fields": ["scope", "status", "applies_when", "does_not_apply_when", "source_refs", "last_used_at"],
            "impact_scopes": ["job_recommendation", "resume", "interview", "chat_personalization", "career"],
            "user_actions": ["confirm", "edit", "archive", "delete", "explain"],
        },
        "memories": service.list_user_memories(user, statuses=statuses),
        "career_portrait": portrait,
        "vector_index": service.vector_index_status(user),
        "context": context,
    })


@router.post("/command")
async def run_memory_command(
    payload: MemoryCommandPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return APIResponse.ok(MemoryService(db).handle_memory_command(user, payload.text))


@router.post("/maintenance")
async def run_memory_maintenance(
    payload: Optional[MemoryMaintenancePayload] = None,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    payload = payload or MemoryMaintenancePayload()
    result = service.run_maintenance(
        None if payload.include_all_users else user,
        batch_size=payload.batch_size,
        cursor_user_id=payload.cursor_user_id,
    )
    return APIResponse.ok(result)


@router.post("/merge-anonymous")
async def merge_anonymous_memory(
    payload: MemoryMergeAnonymousPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    counts = MemoryService(db).merge_anonymous_user(user, payload.anonymous_user_id)
    return APIResponse.ok({"merged": counts})


@router.post("/clear")
async def clear_memories(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    memories = service.list_user_memories(user, statuses=("active", "candidate"))
    for memory in memories:
        memory_id = memory.get("memory_id")
        if memory_id:
            service.archive_memory(user, memory_id)
    return APIResponse.ok({"cleared": True, "count": len(memories)})


@router.post("/extract")
async def extract_memory_from_conversation(
    payload: MemoryExtractPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    latest = payload.latest_message or (payload.messages[-1].content if payload.messages else "")
    request = ChatRequest(
        user_id=payload.user_id or str(user.provider_user_id or user.id),
        message=latest,
        history=payload.messages[:-1] if payload.messages else None,
        agent_mode=True,
    )
    intent = payload.intent or IntentRouter.route(request)["intent"]
    service = MemoryService(db)
    suggestions = service.extract_memory_from_conversation(request, intent)
    written, candidates, blocked = service.persist_memory_decisions(user, suggestions)
    return APIResponse.ok({
        "memory_decisions": suggestions,
        "written_memories": written,
        "memory_candidates": candidates,
        "blocked_memories": blocked,
    })


@router.post("/eval/run")
async def run_memory_eval(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return APIResponse.ok(MemoryEvalService(db).run(user))


@router.get("/{memory_id}/explain")
async def explain_memory(
    memory_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    explanation = MemoryService(db).explain_memory(user, memory_id)
    if not explanation:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="记忆不存在")
    return APIResponse.ok(explanation)


@router.get("/{memory_id}/links")
async def list_memory_links(
    memory_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    return APIResponse.ok({"links": service.list_memory_links(user, memory_id)})


@router.put("/{memory_id}")
async def update_memory(
    memory_id: str,
    payload: MemoryUpdatePayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    memory = service.update_memory(user, memory_id, payload.dict(exclude_none=True))
    if not memory:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="记忆不存在")
    return APIResponse.ok({"memory": memory})


@router.post("/{memory_id}/archive")
async def archive_memory(
    memory_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    ok = MemoryService(db).archive_memory(user, memory_id)
    if not ok:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="记忆不存在")
    return APIResponse.ok({"archived": True})


@router.delete("/{memory_id}/purge")
async def purge_memory(
    memory_id: str,
    payload: Optional[MemoryPurgePayload] = None,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    payload = payload or MemoryPurgePayload()
    ok = MemoryService(db).purge_memory(user, memory_id, include_source_events=payload.include_source_events)
    if not ok:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="记忆不存在")
    return APIResponse.ok({"purged": True})


@router.delete("/{memory_id}")
async def delete_memory(
    memory_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    ok = MemoryService(db).delete_memory(user, memory_id)
    if not ok:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="记忆不存在")
    return APIResponse.ok({"deleted": True})
