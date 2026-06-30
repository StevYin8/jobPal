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
    """Durable, user-visible memory note used by jojo.

    This is the note layer of Jojo's Memory OS. The table name stays
    agent_memories so existing APIs and deployments remain compatible.
    """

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
    scope = Column(String(40), nullable=False, default="career")
    source_refs = Column(JSON, nullable=True)
    source_event_ids = Column(JSON, nullable=True)
    summary = Column(Text, nullable=True)
    keywords = Column(JSON, nullable=True)
    tags = Column(JSON, nullable=True)
    importance = Column(Float, nullable=False, default=0.5)
    memory_strength = Column(Float, nullable=False, default=0.5)
    retention_policy = Column(String(40), nullable=False, default="standard")
    valid_until = Column(DateTime, nullable=True)
    last_used_at = Column(DateTime, nullable=True)
    use_count = Column(Integer, nullable=False, default=0)
    embedding = Column(JSON, nullable=True)
    canonical_field = Column(String(120), nullable=True)
    supersedes_memory_id = Column(String(80), nullable=True)
    memory_level = Column(String(40), nullable=False, default="long_term")
    lifecycle_state = Column(String(40), nullable=False, default="generated")
    parent_memory_id = Column(String(80), nullable=True)
    version = Column(Integer, nullable=False, default=1)
    version_group_id = Column(String(80), nullable=True)
    last_reinforced_at = Column(DateTime, nullable=True)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memories_user_status", "user_id", "status"),
        Index("idx_agent_memories_user_type", "user_id", "memory_type"),
        Index("idx_agent_memories_user_key", "user_id", "key"),
        Index("idx_agent_memories_user_level", "user_id", "memory_level"),
        Index("idx_agent_memories_updated", "updated_at"),
    )


class AgentMemoryEvent(Base):
    """Immutable-ish career episode or behavior event.

    Events are the source of truth for what happened. Durable memories are
    derived from them only when policy allows promotion.
    """

    __tablename__ = "agent_memory_events"

    id = Column(Integer, primary_key=True, autoincrement=True)
    event_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    session_id = Column(String(120), nullable=True, index=True)
    correlation_id = Column(String(120), nullable=True, index=True)
    episode_id = Column(String(80), nullable=True, index=True)
    schema_version = Column(Integer, nullable=False, default=1)
    event_type = Column(String(80), nullable=False)
    subject_type = Column(String(60), nullable=True)
    subject_id = Column(String(120), nullable=True)
    source = Column(String(80), nullable=False, default="client")
    text = Column(Text, nullable=True)
    payload_json = Column(JSON, nullable=True)
    privacy_level = Column(String(40), nullable=False, default="normal")
    retention_policy = Column(String(40), nullable=False, default="standard")
    importance = Column(Float, nullable=False, default=0.3)
    embedding = Column(JSON, nullable=True)
    occurred_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memory_events_user_type", "user_id", "event_type"),
        Index("idx_agent_memory_events_user_time", "user_id", "occurred_at"),
        Index("idx_agent_memory_events_user_episode", "user_id", "episode_id"),
        Index("idx_agent_memory_events_subject", "subject_type", "subject_id"),
    )


class AgentMemoryEpisode(Base):
    """Grouped career episode built from immutable behavior events."""

    __tablename__ = "agent_memory_episodes"

    id = Column(Integer, primary_key=True, autoincrement=True)
    episode_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    session_id = Column(String(120), nullable=True, index=True)
    correlation_id = Column(String(120), nullable=True, index=True)
    episode_type = Column(String(80), nullable=False, default="career_activity")
    title = Column(String(240), nullable=False, default="求职活动")
    summary = Column(Text, nullable=True)
    status = Column(String(40), nullable=False, default="open")
    source = Column(String(80), nullable=False, default="system")
    event_ids = Column(JSON, nullable=True)
    subject_ids = Column(JSON, nullable=True)
    signals_json = Column(JSON, nullable=True)
    privacy_level = Column(String(40), nullable=False, default="normal")
    importance = Column(Float, nullable=False, default=0.3)
    memory_strength = Column(Float, nullable=False, default=0.5)
    start_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    end_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    metadata_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memory_episodes_user_type", "user_id", "episode_type"),
        Index("idx_agent_memory_episodes_user_status", "user_id", "status"),
        Index("idx_agent_memory_episodes_user_time", "user_id", "end_at"),
    )


class AgentMemoryLink(Base):
    """Typed relationship between two memory notes."""

    __tablename__ = "agent_memory_links"

    id = Column(Integer, primary_key=True, autoincrement=True)
    link_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    from_memory_id = Column(String(80), nullable=False, index=True)
    to_memory_id = Column(String(80), nullable=False, index=True)
    relation_type = Column(String(40), nullable=False, default="same_topic")
    weight = Column(Float, nullable=False, default=0.5)
    reason = Column(Text, nullable=True)
    judge_source = Column(String(80), nullable=False, default="heuristic")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memory_links_user_from", "user_id", "from_memory_id"),
        Index("idx_agent_memory_links_user_to", "user_id", "to_memory_id"),
    )


class AgentMemoryJob(Base):
    """Durable background jobs for Jojo memory refinement.

    This keeps LLM episode building, memory-note enrichment, link judgement,
    portrait canonicalization, and vector reindexing off hot user actions while
    preserving retry and failure state.
    """

    __tablename__ = "agent_memory_jobs"

    id = Column(Integer, primary_key=True, autoincrement=True)
    job_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    job_type = Column(String(80), nullable=False, index=True)
    target_type = Column(String(60), nullable=False, default="memory")
    target_id = Column(String(120), nullable=True, index=True)
    status = Column(String(40), nullable=False, default="queued", index=True)
    priority = Column(Integer, nullable=False, default=50)
    payload_json = Column(JSON, nullable=True)
    result_json = Column(JSON, nullable=True)
    error = Column(Text, nullable=True)
    attempt_count = Column(Integer, nullable=False, default=0)
    max_attempts = Column(Integer, nullable=False, default=5)
    run_after = Column(DateTime, nullable=False, default=datetime.utcnow, index=True)
    locked_at = Column(DateTime, nullable=True)
    locked_by = Column(String(120), nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memory_jobs_user_status", "user_id", "status"),
        Index("idx_agent_memory_jobs_due", "status", "run_after", "priority"),
        Index("idx_agent_memory_jobs_target", "user_id", "job_type", "target_type", "target_id"),
    )


class AgentMemoryVectorIndex(Base):
    """Separate vector/search index row for each Jojo memory note."""

    __tablename__ = "agent_memory_vector_index"

    id = Column(Integer, primary_key=True, autoincrement=True)
    memory_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    status = Column(String(20), nullable=False, default="active", index=True)
    memory_type = Column(String(50), nullable=False, default="explicit")
    scope = Column(String(40), nullable=False, default="career")
    retrieval_text = Column(Text, nullable=True)
    keywords = Column(JSON, nullable=True)
    embedding = Column(JSON, nullable=True)
    embedding_backend = Column(String(80), nullable=True)
    embedding_version = Column(String(80), nullable=True)
    metadata_json = Column(JSON, nullable=True)
    source_memory_updated_at = Column(DateTime, nullable=True)
    last_indexed_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memory_vector_user_status", "user_id", "status"),
        Index("idx_agent_memory_vector_user_scope", "user_id", "scope"),
        Index("idx_agent_memory_vector_indexed", "last_indexed_at"),
    )


class AgentMemoryAuditLog(Base):
    """Audit trail for memory operations and user controls."""

    __tablename__ = "agent_memory_audit_logs"

    id = Column(Integer, primary_key=True, autoincrement=True)
    audit_id = Column(String(80), nullable=False, unique=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    memory_id = Column(String(80), nullable=True, index=True)
    event_id = Column(String(80), nullable=True, index=True)
    operation = Column(String(60), nullable=False)
    actor = Column(String(60), nullable=False, default="system")
    reason = Column(Text, nullable=True)
    before_json = Column(JSON, nullable=True)
    after_json = Column(JSON, nullable=True)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)

    __table_args__ = (
        Index("idx_agent_memory_audit_user_operation", "user_id", "operation"),
        Index("idx_agent_memory_audit_created", "created_at"),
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
