"""Jojo Tool Calling Engine APIs."""
from typing import Any, Dict, Optional

from fastapi import APIRouter, Depends
from fastapi import HTTPException
from fastapi.responses import Response
from urllib.parse import quote
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database import get_db
from app.models.tool_calling import AiAgentTrace, AiGeneratedArtifact, AiToolCall
from app.models.user import User
from app.schemas.common import APIResponse, ErrorCode
from app.services.agent.tool_calling.builtin_tools import build_default_registry
from app.services.agent.tool_calling.router import ToolRouter
from app.services.agent.tool_calling.schemas import ToolExecutionContext
from app.services.agent.tool_calling.tracing import ToolTraceStore


router = APIRouter(prefix="/jojo", tags=["Jojo Tool Calling"])


class ToolCallPayload(BaseModel):
    conversation_id: Optional[str] = None
    planner_run_id: Optional[str] = None
    tool_name: str = Field(..., description="Tool name or legacy alias")
    version: Optional[str] = None
    arguments: Dict[str, Any] = Field(default_factory=dict)


class ToolApprovalPayload(BaseModel):
    approved: bool
    user_note: Optional[str] = None


def _router(db: Session) -> ToolRouter:
    return ToolRouter(
        registry=build_default_registry(),
        trace_store=ToolTraceStore(db),
    )


def _context(user: User, db: Session, payload: Optional[ToolCallPayload] = None) -> ToolExecutionContext:
    return ToolExecutionContext(
        user=user,
        db=db,
        conversation_id=payload.conversation_id if payload else None,
        planner_run_id=payload.planner_run_id if payload else None,
    )


@router.get("/tools")
async def list_jojo_tools(
    category: Optional[str] = None,
    status: Optional[str] = "active",
    model_visible_only: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    registry = build_default_registry()
    return APIResponse.ok({
        "tools": registry.list_tools(
            category=category,
            status=status,
            model_visible_only=model_visible_only,
        )
    })


@router.post("/tool-calls")
async def create_tool_call(
    payload: ToolCallPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    result = _router(db).create_tool_call(_context(user, db, payload), payload.model_dump())
    return APIResponse.ok(result.to_dict())


@router.post("/tool-calls/{tool_call_id}/execute")
async def execute_tool_call(
    tool_call_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    call = db.query(AiToolCall).filter(AiToolCall.id == tool_call_id).first()
    if not call or call.user_id != user.id:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="工具调用不存在")
    if call.run_id:
        raise HTTPException(409, detail="任务内工具请通过任务接口继续，不能单独执行")
    result = _router(db).execute_tool_call(_context(user, db), tool_call_id)
    return APIResponse.ok(result.to_dict())


@router.post("/tool-calls/{tool_call_id}/approve")
async def approve_tool_call(
    tool_call_id: str,
    payload: ToolApprovalPayload,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    call = db.query(AiToolCall).filter(AiToolCall.id == tool_call_id).first()
    if not call or call.user_id != user.id:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="工具调用不存在")
    if call.run_id:
        raise HTTPException(409, detail="任务内批准请通过任务接口提交")
    result = _router(db).approve_tool_call(tool_call_id, approved=payload.approved, user_note=payload.user_note)
    if not result:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="审批记录不存在")
    return APIResponse.ok(result)


@router.get("/tool-calls/{tool_call_id}")
async def get_tool_call(
    tool_call_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    call = db.query(AiToolCall).filter(AiToolCall.id == tool_call_id).first()
    if not call or call.user_id != user.id:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="工具调用不存在")
    return APIResponse.ok({
        "tool_call_id": call.id,
        "conversation_id": call.conversation_id,
        "planner_run_id": call.planner_run_id,
        "tool_name": call.tool_name,
        "tool_version": call.tool_version,
        "arguments": call.sanitized_arguments,
        "status": call.status,
        "risk_level": call.risk_level,
        "requires_approval": call.requires_approval,
        "approval_status": call.approval_status,
        "result": call.result,
        "result_summary": call.result_summary,
        "error_code": call.error_code,
        "error_message": call.error_message,
        "latency_ms": call.latency_ms,
        "created_at": call.created_at.isoformat() if call.created_at else None,
        "started_at": call.started_at.isoformat() if call.started_at else None,
        "finished_at": call.finished_at.isoformat() if call.finished_at else None,
    })


@router.get("/conversations/{conversation_id}/trace")
async def get_conversation_trace(
    conversation_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    calls = (
        db.query(AiToolCall)
        .filter(AiToolCall.user_id == user.id, AiToolCall.conversation_id == conversation_id)
        .order_by(AiToolCall.created_at.asc())
        .all()
    )
    traces = (
        db.query(AiAgentTrace)
        .filter(AiAgentTrace.user_id == user.id, AiAgentTrace.conversation_id == conversation_id)
        .order_by(AiAgentTrace.created_at.asc())
        .all()
    )
    return APIResponse.ok({
        "conversation_id": conversation_id,
        "tool_calls": [
            {
                "tool_call_id": call.id,
                "tool_name": call.tool_name,
                "status": call.status,
                "summary": call.result_summary,
                "latency_ms": call.latency_ms,
                "created_at": call.created_at.isoformat() if call.created_at else None,
            }
            for call in calls
        ],
        "agent_traces": [
            {
                "trace_id": trace.id,
                "trace_type": trace.trace_type,
                "step_name": trace.step_name,
                "input": trace.input,
                "output": trace.output,
                "metadata": trace.metadata_json,
                "created_at": trace.created_at.isoformat() if trace.created_at else None,
            }
            for trace in traces
        ],
    })


@router.get("/artifacts")
async def list_generated_artifacts(
    artifact_type: Optional[str] = None,
    status: Optional[str] = None,
    limit: int = 50,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    query = db.query(AiGeneratedArtifact).filter(AiGeneratedArtifact.user_id == user.id)
    query = query.filter(AiGeneratedArtifact.status.notin_(["internal_draft", "review_ready"]))
    if artifact_type:
        query = query.filter(AiGeneratedArtifact.artifact_type == artifact_type)
    if status:
        query = query.filter(AiGeneratedArtifact.status == status)
    rows = query.order_by(AiGeneratedArtifact.created_at.desc()).limit(min(max(limit, 1), 100)).all()
    return APIResponse.ok({
        "artifacts": [_artifact_payload(row) for row in rows],
    })


@router.get("/artifacts/{artifact_id}")
async def get_generated_artifact(
    artifact_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    row = db.query(AiGeneratedArtifact).filter(AiGeneratedArtifact.id == artifact_id).first()
    if not row or row.user_id != user.id:
        return APIResponse.fail(code=ErrorCode.INVALID_INPUT, message="生成物不存在")
    return APIResponse.ok(_artifact_payload(row))


def _artifact_payload(row: AiGeneratedArtifact) -> Dict[str, Any]:
    return {
        "artifact_id": row.id,
        "artifact_type": row.artifact_type,
        "title": row.title,
        "status": row.status,
        "payload": row.payload,
        "conversation_id": row.conversation_id,
        "source_tool_call_id": row.source_tool_call_id,
        "created_at": row.created_at.isoformat() if row.created_at else None,
        "updated_at": row.updated_at.isoformat() if row.updated_at else None,
    }


@router.get("/artifacts/{artifact_id}/download")
async def download_generated_artifact(
    artifact_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db),
):
    row = db.query(AiGeneratedArtifact).filter_by(id=artifact_id, user_id=user.id, status="saved", artifact_type="resume_version").first()
    if not row:
        raise HTTPException(404, detail="已保存版本不存在")
    return Response((row.payload or {}).get("content", ""), media_type="text/markdown; charset=utf-8",
                    headers={"Content-Disposition": "attachment; filename*=UTF-8''" + quote(artifact_id + ".md"), "Cache-Control": "no-store"})
