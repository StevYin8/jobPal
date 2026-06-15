"""
Agent memory APIs for JobPal Career Agent.
"""
from typing import Any, List, Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database import get_db
from app.models.user import User
from app.schemas.chat import ChatMessage, ChatRequest
from app.schemas.common import APIResponse, ErrorCode
from app.services.agent.intent_router import IntentRouter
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
    applies_to_recommendations: bool = True


class MemoryUpdatePayload(BaseModel):
    memory_type: Optional[str] = None
    key: Optional[str] = None
    value: Optional[Any] = None
    confidence: Optional[float] = None
    priority: Optional[str] = None
    visibility: Optional[str] = None
    applies_to_recommendations: Optional[bool] = None


class MemorySearchPayload(BaseModel):
    query: str = ""
    intent: str = "general_qa"
    limit: int = 8


class MemoryExtractPayload(BaseModel):
    user_id: Optional[str] = None
    conversation_id: Optional[str] = None
    messages: List[ChatMessage] = Field(default_factory=list)
    latest_message: Optional[str] = None
    intent: Optional[str] = None


@router.get("/list")
async def list_user_memories(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = MemoryService(db)
    return APIResponse.ok({"memories": service.list_user_memories(user)})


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
    memories = service.search_memory(user, payload.query, payload.intent, limit=payload.limit)
    return APIResponse.ok({
        "memories": memories,
        "summary": service.generate_memory_summary(memories),
    })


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
    written = service.persist_autosaved_memories(user, suggestions)
    return APIResponse.ok({
        "memory_decisions": suggestions,
        "written_memories": written,
    })
