"""Persistence helpers for tool-call traces."""
import hashlib
import json
import uuid
from datetime import datetime, timedelta
from typing import Any, Dict, Optional

from app.models.tool_calling import AiAgentTrace, AiToolApproval, AiToolCache, AiToolCall
from app.services.agent.tool_calling.schemas import ApprovalStatus, ToolCallStatus, ToolExecutionContext, ToolSpec
from app.services.agent.utils import truncate


def new_id(prefix: str) -> str:
    return f"{prefix}_{uuid.uuid4().hex[:24]}"


def stable_hash(payload: Dict[str, Any]) -> str:
    normalized = json.dumps(payload or {}, ensure_ascii=False, sort_keys=True, default=str)
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()


def sanitize_arguments(arguments: Dict[str, Any]) -> Dict[str, Any]:
    redacted_keys = {"password", "token", "secret", "api_key", "access_key", "refresh_token"}
    result = {}
    for key, value in (arguments or {}).items():
        lowered = key.lower()
        if lowered in redacted_keys or any(part in lowered for part in ["password", "secret", "token"]):
            result[key] = "[REDACTED]"
        elif isinstance(value, str):
            result[key] = truncate(value, 2000)
        else:
            result[key] = value
    return result


class ToolTraceStore:
    def __init__(self, db: Any = None):
        self.db = db

    def create_call(
        self,
        context: ToolExecutionContext,
        spec: ToolSpec,
        arguments: Dict[str, Any],
        status: ToolCallStatus = ToolCallStatus.CREATED,
    ) -> str:
        tool_call_id = new_id("tc")
        if not self.db:
            return tool_call_id
        row = AiToolCall(
            id=tool_call_id,
            user_id=context.user_id,
            conversation_id=context.conversation_id,
            planner_run_id=context.planner_run_id,
            tool_name=spec.name,
            tool_version=spec.version,
            arguments=arguments,
            sanitized_arguments=sanitize_arguments(arguments),
            status=status.value,
            risk_level=spec.risk_level.value,
            requires_approval=spec.requires_approval,
            approval_status=ApprovalStatus.NOT_REQUIRED.value,
            idempotency_key=stable_hash({
                "user_id": context.user_id,
                "tool_name": spec.name,
                "tool_version": spec.version,
                "arguments": arguments,
            }),
            created_at=datetime.utcnow(),
        )
        self.db.add(row)
        self.db.commit()
        return tool_call_id

    def get_cached_result(self, spec: ToolSpec, context: ToolExecutionContext, arguments: Dict[str, Any]) -> Optional[Dict[str, Any]]:
        if not self.db or not spec.cache_enabled:
            return None
        input_hash = stable_hash({
            "user_id": context.user_id,
            "tool_name": spec.name,
            "tool_version": spec.version,
            "arguments": arguments,
        })
        row = (
            self.db.query(AiToolCache)
            .filter(AiToolCache.tool_name == spec.name, AiToolCache.input_hash == input_hash)
            .first()
        )
        if not row:
            return None
        if row.expires_at < datetime.utcnow():
            self.db.delete(row)
            self.db.commit()
            return None
        return row.result

    def set_cached_result(
        self,
        spec: ToolSpec,
        context: ToolExecutionContext,
        arguments: Dict[str, Any],
        result: Dict[str, Any],
    ) -> None:
        if not self.db or not spec.cache_enabled or not spec.cache_ttl_seconds:
            return
        input_hash = stable_hash({
            "user_id": context.user_id,
            "tool_name": spec.name,
            "tool_version": spec.version,
            "arguments": arguments,
        })
        expires_at = datetime.utcnow() + timedelta(seconds=int(spec.cache_ttl_seconds))
        row = (
            self.db.query(AiToolCache)
            .filter(AiToolCache.tool_name == spec.name, AiToolCache.input_hash == input_hash)
            .first()
        )
        if row:
            row.result = result
            row.expires_at = expires_at
        else:
            self.db.add(AiToolCache(
                id=new_id("cache"),
                tool_name=spec.name,
                input_hash=input_hash,
                result=result,
                expires_at=expires_at,
                created_at=datetime.utcnow(),
            ))
        self.db.commit()

    def find_succeeded_duplicate(self, call: AiToolCall) -> Optional[AiToolCall]:
        if not self.db or not call.idempotency_key:
            return None
        return (
            self.db.query(AiToolCall)
            .filter(
                AiToolCall.user_id == call.user_id,
                AiToolCall.tool_name == call.tool_name,
                AiToolCall.idempotency_key == call.idempotency_key,
                AiToolCall.status == ToolCallStatus.SUCCEEDED.value,
                AiToolCall.id != call.id,
            )
            .order_by(AiToolCall.created_at.desc())
            .first()
        )

    def update_call(
        self,
        tool_call_id: str,
        status: ToolCallStatus,
        *,
        result: Optional[Dict[str, Any]] = None,
        result_summary: Optional[str] = None,
        error_code: Optional[str] = None,
        error_message: Optional[str] = None,
        latency_ms: Optional[int] = None,
        approval_status: Optional[ApprovalStatus] = None,
        requires_approval: Optional[bool] = None,
        started: bool = False,
        finished: bool = False,
    ) -> None:
        if not self.db:
            return
        row = self.db.query(AiToolCall).filter(AiToolCall.id == tool_call_id).first()
        if not row:
            return
        row.status = status.value
        if result is not None:
            row.result = result
        if result_summary is not None:
            row.result_summary = result_summary
        if error_code is not None:
            row.error_code = error_code
        if error_message is not None:
            row.error_message = error_message
        if latency_ms is not None:
            row.latency_ms = latency_ms
        if approval_status is not None:
            row.approval_status = approval_status.value
        if requires_approval is not None:
            row.requires_approval = requires_approval
        now = datetime.utcnow()
        if started and not row.started_at:
            row.started_at = now
        if finished:
            row.finished_at = now
        self.db.commit()

    def create_approval(
        self,
        context: ToolExecutionContext,
        tool_call_id: str,
        message: str,
        expires_minutes: int = 30,
    ) -> str:
        approval_id = new_id("ta")
        if not self.db:
            return approval_id
        row = AiToolApproval(
            id=approval_id,
            tool_call_id=tool_call_id,
            user_id=context.user_id,
            status=ApprovalStatus.PENDING_USER_APPROVAL.value,
            approval_message=message,
            expires_at=datetime.utcnow() + timedelta(minutes=expires_minutes),
            created_at=datetime.utcnow(),
        )
        self.db.add(row)
        self.db.commit()
        return approval_id

    def update_approval(self, tool_call_id: str, approved: bool, user_note: Optional[str] = None) -> Optional[Dict[str, Any]]:
        if not self.db:
            return None
        approval = (
            self.db.query(AiToolApproval)
            .filter(AiToolApproval.tool_call_id == tool_call_id)
            .order_by(AiToolApproval.created_at.desc())
            .with_for_update()
            .first()
        )
        if not approval:
            return None
        now = datetime.utcnow()
        if approval.expires_at and approval.expires_at <= now:
            approval.status = ApprovalStatus.EXPIRED.value
            self.db.commit()
            return None
        target = ApprovalStatus.APPROVED.value if approved else ApprovalStatus.REJECTED.value
        if approval.status != ApprovalStatus.PENDING_USER_APPROVAL.value:
            if approval.status == target:
                return {"approval_id": approval.id, "tool_call_id": tool_call_id, "status": approval.status}
            return None
        call = self.get_call(tool_call_id)
        if not call or call.run_id or call.status != ToolCallStatus.PENDING_APPROVAL.value:
            return None
        approval.status = ApprovalStatus.APPROVED.value if approved else ApprovalStatus.REJECTED.value
        approval.approval_message = user_note or approval.approval_message
        if approved:
            approval.approved_at = now
        else:
            approval.rejected_at = now
        self.db.commit()
        self.update_call(
            tool_call_id,
            ToolCallStatus.QUEUED if approved else ToolCallStatus.CANCELLED,
            approval_status=ApprovalStatus.APPROVED if approved else ApprovalStatus.REJECTED,
        )
        return {
            "approval_id": approval.id,
            "tool_call_id": tool_call_id,
            "status": approval.status,
        }

    def get_call(self, tool_call_id: str) -> Optional[AiToolCall]:
        if not self.db:
            return None
        return self.db.query(AiToolCall).filter(AiToolCall.id == tool_call_id).first()

    def get_approval_status(self, tool_call_id: str) -> ApprovalStatus:
        if not self.db:
            return ApprovalStatus.NOT_REQUIRED
        approval = (
            self.db.query(AiToolApproval)
            .filter(AiToolApproval.tool_call_id == tool_call_id)
            .order_by(AiToolApproval.created_at.desc())
            .first()
        )
        if not approval:
            return ApprovalStatus.NOT_REQUIRED
        if approval.status in {ApprovalStatus.PENDING_USER_APPROVAL.value, ApprovalStatus.APPROVED.value} and approval.expires_at and approval.expires_at < datetime.utcnow():
            approval.status = ApprovalStatus.EXPIRED.value
            self.db.commit()
        return ApprovalStatus(approval.status)

    def record_agent_trace(
        self,
        context: ToolExecutionContext,
        trace_type: str,
        step_name: str,
        input_payload: Optional[Dict[str, Any]] = None,
        output_payload: Optional[Dict[str, Any]] = None,
        metadata: Optional[Dict[str, Any]] = None,
    ) -> None:
        if not self.db:
            return
        self.db.add(AiAgentTrace(
            id=new_id("at"),
            user_id=context.user_id,
            conversation_id=context.conversation_id,
            trace_type=trace_type,
            step_name=step_name,
            input=input_payload,
            output=output_payload,
            metadata_json=metadata,
            created_at=datetime.utcnow(),
        ))
        self.db.commit()
