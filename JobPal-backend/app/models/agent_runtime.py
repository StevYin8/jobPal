"""Durable state for bounded Jojo tasks; events are not a source of authority."""
from datetime import datetime

from sqlalchemy import BigInteger, Column, DateTime, ForeignKey, Index, Integer, JSON, String, UniqueConstraint

from app.database import Base


class AgentRun(Base):
    __tablename__ = "agent_runs"

    id = Column(String(80), primary_key=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False)
    active_user_id = Column(BigInteger, nullable=True, unique=True)
    task_id = Column(String(80), nullable=False)
    conversation_id = Column(String(120), nullable=False)
    client_request_id = Column(String(120), nullable=False)
    request_hash = Column(String(64), nullable=False)
    task_type = Column(String(64), nullable=False)
    status = Column(String(32), nullable=False, default="CREATED")
    phase = Column(String(32), nullable=False, default="materials")
    reason_code = Column(String(64), nullable=True)
    state_version = Column(Integer, nullable=False, default=0)
    plan_version = Column(Integer, nullable=False, default=1)
    control_epoch = Column(Integer, nullable=False, default=0)
    last_event_seq = Column(Integer, nullable=False, default=0)
    goal_json = Column(JSON, nullable=False)
    input_refs = Column(JSON, nullable=False, default=dict)
    source_manifest = Column(JSON, nullable=False, default=dict)
    plan_json = Column(JSON, nullable=False, default=list)
    facts_json = Column(JSON, nullable=False, default=dict)
    waiting_json = Column(JSON, nullable=True)
    checkpoint_json = Column(JSON, nullable=False, default=dict)
    artifact_refs = Column(JSON, nullable=False, default=list)
    verification_json = Column(JSON, nullable=True)
    budget_json = Column(JSON, nullable=False)
    usage_json = Column(JSON, nullable=False, default=dict)
    release_manifest = Column(JSON, nullable=False)
    next_attempt_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    lease_owner = Column(String(120), nullable=True)
    lease_token = Column(String(80), nullable=True)
    lease_expires_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    finished_at = Column(DateTime, nullable=True)

    __table_args__ = (
        UniqueConstraint("user_id", "client_request_id", name="uq_agent_run_request"),
        Index("idx_agent_run_user_status", "user_id", "status"),
        Index("idx_agent_run_ready", "status", "next_attempt_at"),
    )


class AgentRunEvent(Base):
    __tablename__ = "agent_run_events"

    id = Column(String(80), primary_key=True)
    run_id = Column(String(80), ForeignKey("agent_runs.id"), nullable=False)
    seq = Column(Integer, nullable=False)
    event_type = Column(String(64), nullable=False)
    request_id = Column(String(120), nullable=True)
    request_hash = Column(String(64), nullable=True)
    payload_json = Column(JSON, nullable=False, default=dict)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)

    __table_args__ = (
        UniqueConstraint("run_id", "seq", name="uq_agent_run_event_seq"),
        UniqueConstraint("run_id", "request_id", name="uq_agent_run_event_request"),
    )
