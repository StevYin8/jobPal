"""Policy checks for Jojo tool calls."""
from typing import Any, Dict

from app.services.agent.tool_calling.schemas import (
    ApprovalStatus,
    PolicyDecision,
    RiskLevel,
    SideEffectLevel,
    ToolExecutionContext,
    ToolSpec,
    ToolStatus,
)


class PolicyEngine:
    """Allowlist-first policy gate.

    L0 and L1 tools are executable by default. L2+ and tools explicitly marked
    requires_approval are converted into approval requests.
    """

    APPROVAL_RISK_LEVELS = {RiskLevel.L2, RiskLevel.L3, RiskLevel.L4}
    APPROVAL_SIDE_EFFECTS = {
        SideEffectLevel.USER_VISIBLE_WRITE,
        SideEffectLevel.EXTERNAL_SIDE_EFFECT,
        SideEffectLevel.IRREVERSIBLE,
    }

    def check(
        self,
        spec: ToolSpec,
        arguments: Dict[str, Any],
        context: ToolExecutionContext,
    ) -> PolicyDecision:
        if spec.status != ToolStatus.ACTIVE:
            return PolicyDecision(
                allowed=False,
                reason=f"Tool is not active: {spec.status.value}",
                error_code="TOOL_DISABLED",
            )

        if spec.risk_level == RiskLevel.L4:
            return PolicyDecision(
                allowed=False,
                reason="L4 irreversible tools are not enabled in the current Jojo runtime.",
                error_code="TOOL_POLICY_DENIED",
            )

        user_id = context.user_id
        if user_id is None:
            return PolicyDecision(
                allowed=False,
                reason="Authenticated user is required for tool calls.",
                error_code="TOOL_POLICY_DENIED",
            )

        requires_approval = (
            spec.requires_approval
            or spec.risk_level in self.APPROVAL_RISK_LEVELS
            or spec.side_effect_level in self.APPROVAL_SIDE_EFFECTS
            or self._requires_contextual_approval(spec, arguments)
        )
        if requires_approval:
            return PolicyDecision(
                allowed=True,
                requires_approval=True,
                approval_status=ApprovalStatus.PENDING_USER_APPROVAL,
                reason="User approval required before execution.",
            )

        return PolicyDecision(allowed=True, approval_status=ApprovalStatus.NOT_REQUIRED)

    def _requires_contextual_approval(self, spec: ToolSpec, arguments: Dict[str, Any]) -> bool:
        if spec.name == "application.record_create":
            status = arguments.get("status") or "applied"
            return status in {"applied", "interviewing", "offered", "accepted", "withdrawn"}
        if spec.name in {"task.update", "application.record_update", "interview.record_update"}:
            return bool(arguments.get("destructive") or arguments.get("status") in {"archived", "withdrawn", "canceled"})
        return False
