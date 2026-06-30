"""Personalized Career Agent APIs."""
from typing import Any, Dict, Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database import get_db
from app.models.user import User
from app.schemas.common import APIResponse, ErrorCode
from app.services.agent.memory_service import MemoryService
from app.services.agent.recommendation_service import RecommendationService
from app.services.agent.user_model_service import CareerUserModelService


router = APIRouter(prefix="/agent", tags=["Career Agent"])


class FeedbackPayload(BaseModel):
    event_type: str = Field(..., description="not_interested/view_job/recommended_job_clicked/etc")
    job_id: Optional[int] = None
    reason: Optional[str] = None
    note: Optional[str] = None
    context: Optional[Dict[str, Any]] = None


class TaskStatusPayload(BaseModel):
    status: str = Field(..., description="open/done/archived")


@router.get("/user-model")
async def get_user_model(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    model = CareerUserModelService(db).build(user)
    return APIResponse.ok({"user_model": model})


@router.get("/recommendations/jobs")
async def get_job_recommendations(
    limit: int = 12,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    limit = max(1, min(limit, 30))
    result = RecommendationService(db).recommend_jobs(user, limit=limit)
    return APIResponse.ok(result)


@router.post("/feedback")
async def record_agent_feedback(
    payload: FeedbackPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    result = RecommendationService(db).record_feedback(
        user=user,
        event_type=payload.event_type,
        job_id=payload.job_id,
        reason=payload.reason,
        note=payload.note,
        context=payload.context,
    )
    try:
        negative_feedback_types = {"not_interested", "irrelevant", "too_hard", "not_fit", "not_relevant", "hide_job"}
        positive_feedback_aliases = {
            "interested": "job_saved",
            "applied": "job_applied",
            "view_job": "job_viewed",
            "recommended_job_clicked": "job_viewed",
            "save_job": "job_saved",
            "job_saved": "job_saved",
            "apply_click": "job_apply_clicked",
            "apply_clicked": "job_apply_clicked",
        }
        if payload.event_type in negative_feedback_types:
            memory_event_type = "job_not_interested"
        elif payload.event_type in positive_feedback_aliases:
            memory_event_type = positive_feedback_aliases[payload.event_type]
        else:
            memory_event_type = payload.event_type
        event_payload = dict(payload.context or {})
        event_payload.update({
            "job_id": payload.job_id,
            "reason": payload.reason,
            "note": payload.note,
        })
        memory_result = MemoryService(db).record_event(
            user,
            {
                "event_type": memory_event_type,
                "subject_type": "job" if payload.job_id else "agent_feedback",
                "subject_id": payload.job_id,
                "source": "web_or_client_feedback",
                "payload": event_payload,
                "importance": 0.55,
            },
            promote=True,
        )
        result["memory_event"] = memory_result.get("event")
        result["memory_candidates"] = memory_result.get("memory_candidates", [])
        result["written_memories"] = memory_result.get("written_memories", [])
    except Exception as exc:
        result["memory_event_error"] = str(exc)
    return APIResponse.ok(result)


@router.get("/tasks")
async def list_agent_tasks(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return APIResponse.ok({"tasks": RecommendationService(db).list_tasks(user)})


@router.put("/tasks/{task_id}")
async def update_agent_task(
    task_id: str,
    payload: TaskStatusPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    task = RecommendationService(db).update_task_status(user, task_id, payload.status)
    if not task:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="任务不存在")
    return APIResponse.ok({"task": task})
