"""Tool router that validates, policy-checks, approves, and executes calls."""
from typing import Any, Dict, Optional

from app.services.agent.tool_calling.errors import ToolCallingError
from app.services.agent.tool_calling.executor import ToolExecutor
from app.services.agent.tool_calling.policy import PolicyEngine
from app.services.agent.tool_calling.registry import ToolRegistry
from app.services.agent.tool_calling.schemas import ApprovalStatus, SideEffectLevel, ToolCallStatus, ToolExecutionContext, ToolExecutionResult
from app.services.agent.tool_calling.tracing import ToolTraceStore, new_id
from app.services.agent.tool_calling.validator import validate_json_schema


class ToolRouter:
    def __init__(
        self,
        registry: ToolRegistry,
        policy_engine: Optional[PolicyEngine] = None,
        trace_store: Optional[ToolTraceStore] = None,
    ):
        self.registry = registry
        self.policy_engine = policy_engine or PolicyEngine()
        self.trace_store = trace_store or ToolTraceStore()
        self.executor = ToolExecutor(self.trace_store)

    def create_tool_call(self, context: ToolExecutionContext, request: Dict[str, Any]) -> ToolExecutionResult:
        tool_call_id = None
        tool_name = request.get("tool_name") or request.get("name") or "unknown"
        try:
            arguments = request.get("arguments") or {}
            version = request.get("version")
            tool = self.registry.get(tool_name, version=version)
            tool_call_id = self.trace_store.create_call(context, tool.spec, arguments, status=ToolCallStatus.CREATED)
            self.trace_store.update_call(tool_call_id, ToolCallStatus.VALIDATING)
            validated_args = validate_json_schema(tool.spec.input_schema, arguments)
            self.trace_store.update_call(tool_call_id, ToolCallStatus.POLICY_CHECKING)
            decision = self.policy_engine.check(tool.spec, validated_args, context)
            if not decision.allowed:
                self.trace_store.update_call(
                    tool_call_id,
                    ToolCallStatus.POLICY_DENIED,
                    error_code=decision.error_code or "TOOL_POLICY_DENIED",
                    error_message=decision.reason,
                    finished=True,
                )
                return ToolExecutionResult(
                    tool_call_id=tool_call_id,
                    tool_name=tool.spec.name,
                    status=ToolCallStatus.POLICY_DENIED,
                    summary=decision.reason or "工具调用被策略拒绝",
                    error={
                        "error_code": decision.error_code or "TOOL_POLICY_DENIED",
                        "message": decision.reason or "Tool call denied by policy.",
                        "recoverable": False,
                    },
                )

            if decision.requires_approval:
                approval_message = self._approval_message(tool.spec.name, validated_args)
                approval_id = self.trace_store.create_approval(context, tool_call_id, approval_message)
                self.trace_store.update_call(
                    tool_call_id,
                    ToolCallStatus.PENDING_APPROVAL,
                    result={"approval_id": approval_id, "approval_message": approval_message},
                    result_summary=approval_message,
                    approval_status=ApprovalStatus.PENDING_USER_APPROVAL,
                    requires_approval=True,
                )
                return ToolExecutionResult(
                    tool_call_id=tool_call_id,
                    tool_name=tool.spec.name,
                    status=ToolCallStatus.PENDING_APPROVAL,
                    result={"approval_id": approval_id, "approval_message": approval_message},
                    summary=approval_message,
                    metadata={"model_visible": True},
                )

            self.trace_store.update_call(
                tool_call_id,
                ToolCallStatus.QUEUED,
                result={"arguments": validated_args},
                approval_status=ApprovalStatus.NOT_REQUIRED,
            )
            return ToolExecutionResult(
                tool_call_id=tool_call_id,
                tool_name=tool.spec.name,
                status=ToolCallStatus.QUEUED,
                result={"arguments": validated_args},
                summary=f"{tool.spec.display_name} 已进入执行队列",
                metadata={"model_visible": True},
            )
        except ToolCallingError as exc:
            if tool_call_id:
                self.trace_store.update_call(
                    tool_call_id,
                    ToolCallStatus.VALIDATION_FAILED,
                    error_code=exc.error_code,
                    error_message=exc.message,
                    finished=True,
                )
            return self._error_result(
                request.get("tool_name") or request.get("name") or "unknown",
                ToolCallStatus.VALIDATION_FAILED,
                exc,
                tool_call_id=tool_call_id,
            )

    def execute_tool_call(self, context: ToolExecutionContext, tool_call_id: str) -> ToolExecutionResult:
        row = self.trace_store.get_call(tool_call_id)
        if row and row.user_id != context.user_id:
            row = None
        if not row:
            return ToolExecutionResult(
                tool_call_id=tool_call_id,
                tool_name="unknown",
                status=ToolCallStatus.FAILED,
                summary="工具调用不存在",
                error={
                    "error_code": "TOOL_CALL_NOT_FOUND",
                    "message": "Tool call not found.",
                    "recoverable": False,
                },
            )
        if row.run_id:
            return ToolExecutionResult(tool_call_id=tool_call_id, tool_name=row.tool_name,
                                       status=ToolCallStatus.POLICY_DENIED, summary="请通过任务接口继续此操作")
        if row.status == ToolCallStatus.SUCCEEDED.value:
            return ToolExecutionResult(tool_call_id=tool_call_id, tool_name=row.tool_name,
                                       status=ToolCallStatus.SUCCEEDED, result=row.result or {}, summary=row.result_summary or "已完成")
        if row.status not in {ToolCallStatus.QUEUED.value, ToolCallStatus.PENDING_APPROVAL.value}:
            return ToolExecutionResult(tool_call_id=tool_call_id, tool_name=row.tool_name,
                                       status=ToolCallStatus.POLICY_DENIED, summary="当前工具状态不允许再次执行")
        tool = self.registry.get(row.tool_name, version=row.tool_version)
        arguments = validate_json_schema(tool.spec.input_schema, row.arguments or {})
        decision = self.policy_engine.check(tool.spec, arguments, context)
        if not decision.allowed:
            return ToolExecutionResult(tool_call_id=tool_call_id, tool_name=row.tool_name,
                                       status=ToolCallStatus.POLICY_DENIED, summary=decision.reason or "策略已拒绝执行")
        if decision.requires_approval and not row.requires_approval:
            return ToolExecutionResult(tool_call_id=tool_call_id, tool_name=row.tool_name,
                                       status=ToolCallStatus.POLICY_DENIED, summary="策略变化，需要重新申请批准")
        if row.requires_approval:
            approval_status = self.trace_store.get_approval_status(tool_call_id)
            if approval_status != ApprovalStatus.APPROVED:
                return ToolExecutionResult(
                    tool_call_id=tool_call_id,
                    tool_name=tool.spec.name,
                    status=ToolCallStatus.PENDING_APPROVAL,
                    summary="工具调用正在等待用户确认",
                    result={"approval_status": approval_status.value},
                    metadata={"model_visible": True},
                )
        if tool.spec.side_effect_level != SideEffectLevel.READ_ONLY:
            duplicate = self.trace_store.find_succeeded_duplicate(row)
            if duplicate:
                result = ToolExecutionResult(
                    tool_call_id=tool_call_id,
                    tool_name=tool.spec.name,
                    status=ToolCallStatus.SUCCEEDED,
                    result=duplicate.result or {},
                    summary=duplicate.result_summary or f"{tool.spec.display_name} 已复用近期相同执行结果",
                    metadata={"model_visible": True, "idempotent_replay_of": duplicate.id},
                )
                self.trace_store.update_call(
                    tool_call_id,
                    ToolCallStatus.SUCCEEDED,
                    result=result.result,
                    result_summary=result.summary,
                    latency_ms=0,
                    finished=True,
                )
                self.trace_store.record_agent_trace(
                    context,
                    trace_type="tool_idempotency_replay",
                    step_name=tool.spec.name,
                    input_payload={"arguments": arguments},
                    output_payload=result.to_dict(),
                    metadata={"source_tool_call_id": duplicate.id},
                )
                return result
        return self.executor.execute(tool, arguments, context, tool_call_id)

    def handle_tool_call(self, context: ToolExecutionContext, request: Dict[str, Any]) -> ToolExecutionResult:
        created = self.create_tool_call(context, request)
        if created.status != ToolCallStatus.QUEUED:
            return created
        if not self.trace_store.db:
            tool = self.registry.get(created.tool_name)
            arguments = (created.result or {}).get("arguments") or {}
            return self.executor.execute(tool, arguments, context, created.tool_call_id)
        return self.execute_tool_call(context, created.tool_call_id)

    def approve_tool_call(self, tool_call_id: str, approved: bool, user_note: Optional[str] = None) -> Optional[Dict[str, Any]]:
        return self.trace_store.update_approval(tool_call_id, approved=approved, user_note=user_note)

    def _error_result(
        self,
        tool_name: str,
        status: ToolCallStatus,
        exc: ToolCallingError,
        tool_call_id: Optional[str] = None,
    ) -> ToolExecutionResult:
        return ToolExecutionResult(
            tool_call_id=tool_call_id or new_id("tc"),
            tool_name=tool_name,
            status=status,
            summary=exc.message,
            error=exc.to_dict(),
            metadata={"model_visible": True},
        )

    def _approval_message(self, tool_name: str, arguments: Dict[str, Any]) -> str:
        if tool_name == "calendar.reminder_create":
            return f"Jojo 想为你创建提醒：{arguments.get('title') or '求职提醒'}"
        if tool_name == "email.draft_create":
            return f"Jojo 想生成并保存邮件草稿：{arguments.get('subject') or '求职邮件'}"
        if tool_name == "application.record_create":
            return f"Jojo 想创建投递记录：{arguments.get('company_name') or '目标公司'} / {arguments.get('position') or '目标岗位'}"
        if tool_name == "resume.version_create":
            return f"Jojo 想保存一版新的简历版本：{arguments.get('title') or '目标岗位版本'}"
        return f"Jojo 想执行 {tool_name}，需要你确认。"
