"""Add personalized career agent tables.

Revision ID: 20260615_000001
Revises: 20260605_000001
Create Date: 2026-06-15

"""
from alembic import op
import sqlalchemy as sa


revision = "20260615_000001"
down_revision = "20260605_000001"
branch_labels = None
depends_on = None


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return any(index.get("name") == index_name for index in inspector.get_indexes(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table("agent_memories"):
        op.create_table(
            "agent_memories",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("memory_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("memory_type", sa.String(length=50), nullable=False, server_default="explicit"),
            sa.Column("key", sa.String(length=120), nullable=False, server_default="note"),
            sa.Column("value", sa.Text(), nullable=True),
            sa.Column("source", sa.String(length=80), nullable=True),
            sa.Column("confidence", sa.Float(), nullable=False, server_default="0.9"),
            sa.Column("priority", sa.String(length=20), nullable=False, server_default="medium"),
            sa.Column("visibility", sa.String(length=40), nullable=False, server_default="user_visible"),
            sa.Column("status", sa.String(length=20), nullable=False, server_default="active"),
            sa.Column("applies_to_recommendations", sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column("decision_reason", sa.Text(), nullable=True),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("memory_id"),
        )
    inspector = sa.inspect(bind)
    if not _has_index(inspector, "agent_memories", "idx_agent_memories_user_status"):
        op.create_index("idx_agent_memories_user_status", "agent_memories", ["user_id", "status"], unique=False)
    if not _has_index(inspector, "agent_memories", "idx_agent_memories_user_type"):
        op.create_index("idx_agent_memories_user_type", "agent_memories", ["user_id", "memory_type"], unique=False)
    if not _has_index(inspector, "agent_memories", "idx_agent_memories_updated"):
        op.create_index("idx_agent_memories_updated", "agent_memories", ["updated_at"], unique=False)

    if not inspector.has_table("agent_feedback"):
        op.create_table(
            "agent_feedback",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("job_id", sa.BigInteger(), nullable=True),
            sa.Column("event_type", sa.String(length=60), nullable=False),
            sa.Column("reason", sa.String(length=80), nullable=True),
            sa.Column("note", sa.Text(), nullable=True),
            sa.Column("context_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
            sa.PrimaryKeyConstraint("id"),
        )
    inspector = sa.inspect(bind)
    if not _has_index(inspector, "agent_feedback", "idx_agent_feedback_user_event"):
        op.create_index("idx_agent_feedback_user_event", "agent_feedback", ["user_id", "event_type"], unique=False)
    if not _has_index(inspector, "agent_feedback", "idx_agent_feedback_user_job"):
        op.create_index("idx_agent_feedback_user_job", "agent_feedback", ["user_id", "job_id"], unique=False)
    if not _has_index(inspector, "agent_feedback", "idx_agent_feedback_created"):
        op.create_index("idx_agent_feedback_created", "agent_feedback", ["created_at"], unique=False)

    if not inspector.has_table("agent_tasks"):
        op.create_table(
            "agent_tasks",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("task_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("task_type", sa.String(length=60), nullable=False, server_default="general"),
            sa.Column("title", sa.String(length=255), nullable=False),
            sa.Column("description", sa.Text(), nullable=True),
            sa.Column("status", sa.String(length=30), nullable=False, server_default="open"),
            sa.Column("priority", sa.String(length=20), nullable=False, server_default="medium"),
            sa.Column("due_at", sa.DateTime(), nullable=True),
            sa.Column("source", sa.String(length=80), nullable=True),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("task_id"),
        )
    inspector = sa.inspect(bind)
    if not _has_index(inspector, "agent_tasks", "idx_agent_tasks_user_status"):
        op.create_index("idx_agent_tasks_user_status", "agent_tasks", ["user_id", "status"], unique=False)
    if not _has_index(inspector, "agent_tasks", "idx_agent_tasks_due"):
        op.create_index("idx_agent_tasks_due", "agent_tasks", ["due_at"], unique=False)

    if not inspector.has_table("job_intelligence"):
        op.create_table(
            "job_intelligence",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("job_id", sa.BigInteger(), nullable=False),
            sa.Column("core_skills", sa.JSON(), nullable=True),
            sa.Column("soft_skills", sa.JSON(), nullable=True),
            sa.Column("hidden_requirements", sa.JSON(), nullable=True),
            sa.Column("seniority", sa.String(length=60), nullable=True),
            sa.Column("role_family", sa.String(length=80), nullable=True),
            sa.Column("industry_tags", sa.JSON(), nullable=True),
            sa.Column("hard_constraints", sa.JSON(), nullable=True),
            sa.Column("risk_tags", sa.JSON(), nullable=True),
            sa.Column("fit_tags", sa.JSON(), nullable=True),
            sa.Column("summary", sa.Text(), nullable=True),
            sa.Column("parser_version", sa.String(length=40), nullable=False, server_default="heuristic_v1"),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("job_id"),
        )
        op.create_index("ix_job_intelligence_job_id", "job_intelligence", ["job_id"], unique=False)

    if not inspector.has_table("job_embeddings"):
        op.create_table(
            "job_embeddings",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("job_id", sa.BigInteger(), nullable=False),
            sa.Column("vector", sa.JSON(), nullable=True, quote=True),
            sa.Column("backend", sa.String(length=60), nullable=False, server_default="hash_fallback"),
            sa.Column("text_hash", sa.String(length=64), nullable=False),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("job_id"),
        )
        op.create_index("ix_job_embeddings_job_id", "job_embeddings", ["job_id"], unique=False)


def downgrade() -> None:
    for table in ["job_embeddings", "job_intelligence", "agent_tasks", "agent_feedback", "agent_memories"]:
        op.drop_table(table)
