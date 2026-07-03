"""Tool executor for Jojo."""
import time
from typing import Any, Dict

from loguru import logger

from app.services.agent.tool_calling.errors import ToolCallingError, ToolTimeoutError
from app.services.agent.tool_calling.registry import BaseTool
from app.services.agent.tool_calling.schemas import SideEffectLevel, ToolCallStatus, ToolExecutionContext, ToolExecutionResult
from app.services.agent.tool_calling.tracing import ToolTraceStore


class ToolExecutor:
    def __init__(self, trace_store: ToolTraceStore):
        self.trace_store = trace_store

    def execute(
        self,
        tool: BaseTool,
        arguments: Dict[str, Any],
        context: ToolExecutionContext,
        tool_call_id: str,
    ) -> ToolExecutionResult:
        self.trace_store.update_call(tool_call_id, ToolCallStatus.RUNNING, started=True)
        started_at = time.monotonic()
        attempts = 0
        max_attempts = max(1, int(tool.spec.max_retries or 0) + 1)
        cached_payload = self.trace_store.get_cached_result(tool.spec, context, arguments)
        if cached_payload:
            latency_ms = int((time.monotonic() - started_at) * 1000)
            result = ToolExecutionResult(
                tool_call_id=tool_call_id,
                tool_name=tool.spec.name,
                status=ToolCallStatus.SUCCEEDED,
                result=cached_payload.get("result") or {},
                summary=cached_payload.get("summary") or "",
                sources=cached_payload.get("sources") or [],
                warnings=cached_payload.get("warnings") or [],
                metadata={**(cached_payload.get("metadata") or {}), "cached": True, "latency_ms": latency_ms},
            )
            self.trace_store.update_call(
                tool_call_id,
                ToolCallStatus.SUCCEEDED,
                result=result.result,
                result_summary=result.summary,
                latency_ms=latency_ms,
                finished=True,
            )
            self.trace_store.record_agent_trace(
                context,
                trace_type="tool_cache_hit",
                step_name=tool.spec.name,
                input_payload={"arguments": arguments},
                output_payload=result.to_dict(),
                metadata={"status": result.status.value, "cached": True},
            )
            return result

        while attempts < max_attempts:
            attempts += 1
            try:
                previous_tool_call_id = context.metadata.get("tool_call_id")
                context.metadata["tool_call_id"] = tool_call_id
                try:
                    payload = tool.execute(arguments, context) or {}
                finally:
                    if previous_tool_call_id is None:
                        context.metadata.pop("tool_call_id", None)
                    else:
                        context.metadata["tool_call_id"] = previous_tool_call_id
                latency_ms = int((time.monotonic() - started_at) * 1000)
                timeout_ms = int(tool.spec.timeout_ms or 0)
                if timeout_ms and latency_ms > timeout_ms and tool.spec.side_effect_level in {
                    SideEffectLevel.READ_ONLY,
                    SideEffectLevel.ANALYZE,
                }:
                    raise ToolTimeoutError(f"{tool.spec.display_name} exceeded timeout: {latency_ms}ms > {timeout_ms}ms")
                result = ToolExecutionResult(
                    tool_call_id=tool_call_id,
                    tool_name=tool.spec.name,
                    status=ToolCallStatus.SUCCEEDED,
                    result=payload.get("result") or {},
                    summary=payload.get("summary") or "",
                    sources=payload.get("sources") or [],
                    warnings=payload.get("warnings") or [],
                    metadata={
                        **(payload.get("metadata") or {}),
                        "latency_ms": latency_ms,
                        "cached": False,
                        "model_visible": True,
                        "attempts": attempts,
                    },
                )
                self.trace_store.update_call(
                    tool_call_id,
                    ToolCallStatus.SUCCEEDED,
                    result=result.result,
                    result_summary=result.summary,
                    latency_ms=latency_ms,
                    finished=True,
                )
                self.trace_store.record_agent_trace(
                    context,
                    trace_type="tool_call",
                    step_name=tool.spec.name,
                    input_payload={"arguments": arguments},
                    output_payload=result.to_dict(),
                    metadata={"status": result.status.value},
                )
                self.trace_store.set_cached_result(tool.spec, context, arguments, result.to_dict())
                return result
            except ToolCallingError as exc:
                if context.db:
                    context.db.rollback()
                if attempts < max_attempts:
                    self.trace_store.update_call(tool_call_id, ToolCallStatus.RETRYING)
                    continue
                return self._failed_result(tool, context, tool_call_id, exc.to_dict(), started_at)
            except Exception as exc:
                logger.exception("Jojo tool execution failed | tool={}", tool.spec.name)
                if context.db:
                    context.db.rollback()
                if attempts < max_attempts:
                    self.trace_store.update_call(tool_call_id, ToolCallStatus.RETRYING)
                    continue
                error = {
                    "error_code": "TOOL_EXECUTION_FAILED",
                    "message": str(exc),
                    "recoverable": True,
                    "suggested_action": "Retry later or ask user for a narrower request.",
                }
                return self._failed_result(tool, context, tool_call_id, error, started_at)

        error = {
            "error_code": "TOOL_EXECUTION_FAILED",
            "message": "Tool execution failed after retries.",
            "recoverable": True,
        }
        return self._failed_result(tool, context, tool_call_id, error, started_at)

    def _failed_result(
        self,
        tool: BaseTool,
        context: ToolExecutionContext,
        tool_call_id: str,
        error: Dict[str, Any],
        started_at: float,
    ) -> ToolExecutionResult:
        latency_ms = int((time.monotonic() - started_at) * 1000)
        status = ToolCallStatus.TIMEOUT if error.get("error_code") == "TOOL_TIMEOUT" else ToolCallStatus.FAILED
        result = ToolExecutionResult(
            tool_call_id=tool_call_id,
            tool_name=tool.spec.name,
            status=status,
            result={},
            summary=f"{tool.spec.display_name} 执行失败",
            warnings=[],
            error=error,
            metadata={"latency_ms": latency_ms, "cached": False, "model_visible": True},
        )
        self.trace_store.update_call(
            tool_call_id,
            status,
            result=result.result,
            result_summary=result.summary,
            error_code=error.get("error_code"),
            error_message=error.get("message"),
            latency_ms=latency_ms,
            finished=True,
        )
        self.trace_store.record_agent_trace(
            context,
            trace_type="tool_call",
            step_name=tool.spec.name,
            input_payload={},
            output_payload=result.to_dict(),
            metadata={"status": result.status.value},
        )
        return result
