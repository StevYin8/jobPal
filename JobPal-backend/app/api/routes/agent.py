"""Personalized Career Agent APIs."""
from typing import Any, Dict, Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database import get_db
from app.models.user import User
from app.schemas.common import APIResponse, ErrorCode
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

