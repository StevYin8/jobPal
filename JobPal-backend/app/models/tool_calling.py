"""Persistent models for Jojo tool-calling runtime."""
from datetime import datetime

from sqlalchemy import BigInteger, Boolean, Column, DateTime, ForeignKey, Index, Integer, JSON, String, Text, UniqueConstraint

from app.database import Base


class AiTool(Base):
    __tablename__ = "ai_tools"

    id = Column(String(80), primary_key=True)
    name = Column(String(128), nullable=False)
    version = Column(String(32), nullable=False)
    display_name = Column(String(128), nullable=True)
    description = Column(Text, nullable=False)
    category = Column(String(64), nullable=True)
    owner = Column(String(64), nullable=True)
    status = Column(String(32), nullable=False, default="active")
    risk_level = Column(String(16), nullable=False)
    side_effect_level = Column(String(32), nullable=False)
    requires_approval = Column(Boolean, nullable=False, default=False)
    timeout_ms = Column(Integer, nullable=False, default=10000)
    max_retries = Column(Integer, nullable=False, default=0)
    cache_enabled = Column(Boolean, nullable=False, default=False)
    cache_ttl_seconds = Column(Integer, nullable=True)
    input_schema = Column(JSON, nullable=False)
    output_schema = Column(JSON, nullable=True)
    examples = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        UniqueConstraint("name", "version", name="uq_ai_tools_name_version"),
        Index("idx_ai_tools_category_status", "category", "status"),
    )


class AiToolCall(Base):
    __tablename__ = "ai_tool_calls"

    id = Column(String(80), primary_key=True)
    run_id = Column(String(80), nullable=True, index=True)
    operation_id = Column(String(80), nullable=True, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    conversation_id = Column(String(120), nullable=True, index=True)
    planner_run_id = Column(String(120), nullable=True, index=True)
    tool_name = Column(String(128), nullable=False)
    tool_version = Column(String(32), nullable=True)
    arguments = Column(JSON, nullable=False)
    sanitized_arguments = Column(JSON, nullable=True)
    status = Column(String(32), nullable=False)
    risk_level = Column(String(16), nullable=True)
    requires_approval = Column(Boolean, nullable=False, default=False)
    approval_status = Column(String(32), nullable=True)
    result = Column(JSON, nullable=True)
    result_summary = Column(Text, nullable=True)
    error_code = Column(String(64), nullable=True)
    error_message = Column(Text, nullable=True)
    latency_ms = Column(Integer, nullable=True)
    idempotency_key = Column(String(128), nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    started_at = Column(DateTime, nullable=True)
    finished_at = Column(DateTime, nullable=True)

    __table_args__ = (
        Index("idx_ai_tool_calls_user_created", "user_id", "created_at"),
        Index("idx_ai_tool_calls_conversation", "conversation_id"),
        Index("idx_ai_tool_calls_status", "status"),
    )


class AiToolApproval(Base):
    __tablename__ = "ai_tool_approvals"

    id = Column(String(80), primary_key=True)
    tool_call_id = Column(String(80), ForeignKey("ai_tool_calls.id"), nullable=False, index=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    status = Column(String(32), nullable=False)
    approval_message = Column(Text, nullable=True)
    approved_at = Column(DateTime, nullable=True)
    rejected_at = Column(DateTime, nullable=True)
    expires_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)


class AiAgentTrace(Base):
    __tablename__ = "ai_agent_traces"

    id = Column(String(80), primary_key=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    conversation_id = Column(String(120), nullable=True, index=True)
    trace_type = Column(String(64), nullable=False)
    step_name = Column(String(128), nullable=True)
    input = Column(JSON, nullable=True)
    output = Column(JSON, nullable=True)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)

    __table_args__ = (
        Index("idx_ai_agent_traces_user_created", "user_id", "created_at"),
        Index("idx_ai_agent_traces_conversation", "conversation_id"),
    )


class AiToolCache(Base):
    __tablename__ = "ai_tool_cache"

    id = Column(String(80), primary_key=True)
    tool_name = Column(String(128), nullable=False)
    input_hash = Column(String(128), nullable=False)
    result = Column(JSON, nullable=False)
    expires_at = Column(DateTime, nullable=False)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)

    __table_args__ = (
        UniqueConstraint("tool_name", "input_hash", name="uq_ai_tool_cache_tool_input"),
        Index("idx_ai_tool_cache_expires", "expires_at"),
    )


class AiGeneratedArtifact(Base):
    __tablename__ = "ai_generated_artifacts"

    id = Column(String(80), primary_key=True)
    run_id = Column(String(80), nullable=True, index=True)
    operation_id = Column(String(80), nullable=True, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    conversation_id = Column(String(120), nullable=True, index=True)
    artifact_type = Column(String(64), nullable=False, index=True)
    title = Column(String(255), nullable=False)
    status = Column(String(32), nullable=False, default="draft")
    payload = Column(JSON, nullable=False)
    source_tool_call_id = Column(String(80), ForeignKey("ai_tool_calls.id"), nullable=True, index=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_ai_generated_artifacts_user_type", "user_id", "artifact_type"),
        Index("idx_ai_generated_artifacts_user_created", "user_id", "created_at"),
    )
