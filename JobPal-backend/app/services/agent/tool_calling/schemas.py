"""Schemas and constants for Jojo's controlled tool-calling runtime."""
from dataclasses import dataclass, field
from datetime import datetime
from enum import Enum
from typing import Any, Dict, List, Optional


class ToolStatus(str, Enum):
    ACTIVE = "active"
    DISABLED = "disabled"
    DEPRECATED = "deprecated"


class RiskLevel(str, Enum):
    L0 = "L0"
    L1 = "L1"
    L2 = "L2"
    L3 = "L3"
    L4 = "L4"


class SideEffectLevel(str, Enum):
    READ_ONLY = "read_only"
    ANALYZE = "analyze"
    INTERNAL_WRITE = "internal_write"
    USER_VISIBLE_WRITE = "user_visible_write"
    EXTERNAL_SIDE_EFFECT = "external_side_effect"
    IRREVERSIBLE = "irreversible"


class ToolCallStatus(str, Enum):
    CREATED = "CREATED"
    VALIDATING = "VALIDATING"
    VALIDATION_FAILED = "VALIDATION_FAILED"
    POLICY_CHECKING = "POLICY_CHECKING"
    POLICY_DENIED = "POLICY_DENIED"
    PENDING_APPROVAL = "PENDING_APPROVAL"
    QUEUED = "QUEUED"
    RUNNING = "RUNNING"
    RETRYING = "RETRYING"
    SUCCEEDED = "SUCCEEDED"
    FAILED = "FAILED"
    TIMEOUT = "TIMEOUT"
    CANCELLED = "CANCELLED"
    ROLLED_BACK = "ROLLED_BACK"


class ApprovalStatus(str, Enum):
    NOT_REQUIRED = "NOT_REQUIRED"
    PENDING_USER_APPROVAL = "PENDING_USER_APPROVAL"
    APPROVED = "APPROVED"
    REJECTED = "REJECTED"
    EXPIRED = "EXPIRED"


@dataclass(frozen=True)
class ToolSpec:
    """Contract visible to the planner, model adapter, router, and executor."""

    name: str
    version: str
    display_name: str
    description: str
    category: str
    owner: str = "jojo-agent"
    status: ToolStatus = ToolStatus.ACTIVE
    risk_level: RiskLevel = RiskLevel.L0
    side_effect_level: SideEffectLevel = SideEffectLevel.READ_ONLY
    requires_approval: bool = False
    timeout_ms: int = 10000
    max_retries: int = 0
    cache_enabled: bool = False
    cache_ttl_seconds: Optional[int] = None
    input_schema: Dict[str, Any] = field(default_factory=dict)
    output_schema: Dict[str, Any] = field(default_factory=dict)
    examples: List[Dict[str, Any]] = field(default_factory=list)
    aliases: List[str] = field(default_factory=list)
    model_visible: bool = True

    def to_dict(self, model_visible_only: bool = False) -> Dict[str, Any]:
        payload = {
            "name": self.name,
            "version": self.version,
            "display_name": self.display_name,
            "description": self.description,
            "category": self.category,
            "owner": self.owner,
            "status": self.status.value,
            "risk_level": self.risk_level.value,
            "side_effect_level": self.side_effect_level.value,
            "requires_approval": self.requires_approval,
            "timeout_ms": self.timeout_ms,
            "retry_policy": {
                "max_retries": self.max_retries,
            },
            "cache": {
                "enabled": self.cache_enabled,
                "ttl_seconds": self.cache_ttl_seconds,
            },
            "input_schema": self.input_schema,
            "output_schema": self.output_schema,
            "examples": self.examples,
        }
        if not model_visible_only:
            payload["aliases"] = list(self.aliases)
            payload["model_visible"] = self.model_visible
        return payload


@dataclass
class ToolExecutionContext:
    """Runtime context supplied by Jojo orchestration or API callers."""

    user: Any
    db: Any = None
    request: Any = None
    agent_context: Dict[str, Any] = field(default_factory=dict)
    evidence: List[Dict[str, Any]] = field(default_factory=list)
    conversation_id: Optional[str] = None
    planner_run_id: Optional[str] = None
    session_id: Optional[str] = None
    metadata: Dict[str, Any] = field(default_factory=dict)

    @property
    def user_id(self) -> Optional[int]:
        return getattr(self.user, "id", None)


@dataclass
class PolicyDecision:
    allowed: bool
    requires_approval: bool = False
    approval_status: ApprovalStatus = ApprovalStatus.NOT_REQUIRED
    reason: Optional[str] = None
    error_code: Optional[str] = None


@dataclass
class ToolExecutionResult:
    tool_call_id: str
    tool_name: str
    status: ToolCallStatus
    result_type: str = "structured_json"
    result: Dict[str, Any] = field(default_factory=dict)
    summary: str = ""
    sources: List[Dict[str, Any]] = field(default_factory=list)
    warnings: List[str] = field(default_factory=list)
    error: Optional[Dict[str, Any]] = None
    metadata: Dict[str, Any] = field(default_factory=dict)
    created_at: str = field(default_factory=lambda: datetime.utcnow().isoformat())

    def to_dict(self) -> Dict[str, Any]:
        return {
            "tool_call_id": self.tool_call_id,
            "tool_name": self.tool_name,
            "status": self.status.value,
            "result_type": self.result_type,
            "result": self.result,
            "summary": self.summary,
            "sources": self.sources,
            "warnings": self.warnings,
            "error": self.error,
            "metadata": self.metadata,
            "created_at": self.created_at,
        }
