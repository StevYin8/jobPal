"""Persistent career agent models."""
from datetime import datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    Column,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    JSON,
    String,
    Text,
)
from sqlalchemy.sql import func

from app.database import Base


class AgentMemory(Base):
    """Durable, user-visible memory used by jojo."""

    __tablename__ = "agent_memories"

    id = Column(Integer, primary_key=True, autoincrement=True)
    memory_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    memory_type = Column(String(50), nullable=False, default="explicit")
    key = Column(String(120), nullable=False, default="note")
    value = Column(Text, nullable=True)
    source = Column(String(80), nullable=True)
    confidence = Column(Float, nullable=False, default=0.9)
    priority = Column(String(20), nullable=False, default="medium")
    visibility = Column(String(40), nullable=False, default="user_visible")
    status = Column(String(20), nullable=False, default="active")
    applies_to_recommendations = Column(Boolean, nullable=False, default=True)
    decision_reason = Column(Text, nullable=True)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memories_user_status", "user_id", "status"),
        Index("idx_agent_memories_user_type", "user_id", "memory_type"),
        Index("idx_agent_memories_updated", "updated_at"),
    )


class AgentFeedback(Base):
    """User feedback and behavior events that train the recommendation loop."""

    __tablename__ = "agent_feedback"

    id = Column(Integer, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    job_id = Column(BigInteger, nullable=True, index=True)
    event_type = Column(String(60), nullable=False)
    reason = Column(String(80), nullable=True)
    note = Column(Text, nullable=True)
    context_json = Column(JSON, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)

    __table_args__ = (
        Index("idx_agent_feedback_user_event", "user_id", "event_type"),
        Index("idx_agent_feedback_user_job", "user_id", "job_id"),
        Index("idx_agent_feedback_created", "created_at"),
    )


class AgentTask(Base):
    """Proactive jojo task, such as weekly plans and interview prep."""

    __tablename__ = "agent_tasks"

    id = Column(Integer, primary_key=True, autoincrement=True)
    task_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    task_type = Column(String(60), nullable=False, default="general")
    title = Column(String(255), nullable=False)
    description = Column(Text, nullable=True)
    status = Column(String(30), nullable=False, default="open")
    priority = Column(String(20), nullable=False, default="medium")
    due_at = Column(DateTime, nullable=True)
    source = Column(String(80), nullable=True)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_tasks_user_status", "user_id", "status"),
        Index("idx_agent_tasks_due", "due_at"),
    )


class JobIntelligence(Base):
    """Structured JD understanding generated from job text."""

    __tablename__ = "job_intelligence"

    id = Column(Integer, primary_key=True, autoincrement=True)
    job_id = Column(BigInteger, nullable=False, unique=True, index=True)
    core_skills = Column(JSON, nullable=True)
    soft_skills = Column(JSON, nullable=True)
    hidden_requirements = Column(JSON, nullable=True)
    seniority = Column(String(60), nullable=True)
    role_family = Column(String(80), nullable=True)
    industry_tags = Column(JSON, nullable=True)
    hard_constraints = Column(JSON, nullable=True)
    risk_tags = Column(JSON, nullable=True)
    fit_tags = Column(JSON, nullable=True)
    summary = Column(Text, nullable=True)
    parser_version = Column(String(40), nullable=False, default="heuristic_v1")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)


class JobEmbedding(Base):
    """Stored deterministic vector for job recommendation matching."""

    __tablename__ = "job_embeddings"

    id = Column(Integer, primary_key=True, autoincrement=True)
    job_id = Column(BigInteger, nullable=False, unique=True, index=True)
    vector = Column("vector", JSON, nullable=True, quote=True)
    backend = Column(String(60), nullable=False, default="hash_fallback")
    text_hash = Column(String(64), nullable=False)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
