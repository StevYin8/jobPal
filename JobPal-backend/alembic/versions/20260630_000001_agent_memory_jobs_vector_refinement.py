"""Add durable Jojo memory jobs and vector index.

Revision ID: 20260630_000001
Revises: 20260629_000002
Create Date: 2026-06-30
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260630_000001"
down_revision = "20260629_000002"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return column_name in {column["name"] for column in inspector.get_columns(table_name)}


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return index_name in {index.get("name") for index in inspector.get_indexes(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table("agent_memory_links") and not _has_column(inspector, "agent_memory_links", "judge_source"):
        op.add_column(
            "agent_memory_links",
            sa.Column("judge_source", sa.String(length=80), nullable=False, server_default="heuristic"),
        )

    inspector = sa.inspect(bind)
    if not inspector.has_table("agent_memory_jobs"):
        op.create_table(
            "agent_memory_jobs",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("job_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("job_type", sa.String(length=80), nullable=False),
            sa.Column("target_type", sa.String(length=60), nullable=False, server_default="memory"),
            sa.Column("target_id", sa.String(length=120), nullable=True),
            sa.Column("status", sa.String(length=40), nullable=False, server_default="queued"),
            sa.Column("priority", sa.Integer(), nullable=False, server_default="50"),
            sa.Column("payload_json", sa.JSON(), nullable=True),
            sa.Column("result_json", sa.JSON(), nullable=True),
            sa.Column("error", sa.Text(), nullable=True),
            sa.Column("attempt_count", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("max_attempts", sa.Integer(), nullable=False, server_default="5"),
            sa.Column("run_after", sa.DateTime(), nullable=False),
            sa.Column("locked_at", sa.DateTime(), nullable=True),
            sa.Column("locked_by", sa.String(length=120), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("job_id"),
        )
        op.create_index("ix_agent_memory_jobs_user_id", "agent_memory_jobs", ["user_id"], unique=False)
        op.create_index("ix_agent_memory_jobs_job_type", "agent_memory_jobs", ["job_type"], unique=False)
        op.create_index("ix_agent_memory_jobs_target_id", "agent_memory_jobs", ["target_id"], unique=False)
        op.create_index("ix_agent_memory_jobs_status", "agent_memory_jobs", ["status"], unique=False)
        op.create_index("ix_agent_memory_jobs_run_after", "agent_memory_jobs", ["run_after"], unique=False)
        op.create_index("idx_agent_memory_jobs_user_status", "agent_memory_jobs", ["user_id", "status"], unique=False)
        op.create_index("idx_agent_memory_jobs_due", "agent_memory_jobs", ["status", "run_after", "priority"], unique=False)
        op.create_index(
            "idx_agent_memory_jobs_target",
            "agent_memory_jobs",
            ["user_id", "job_type", "target_type", "target_id"],
            unique=False,
        )

    inspector = sa.inspect(bind)
    if not inspector.has_table("agent_memory_vector_index"):
        op.create_table(
            "agent_memory_vector_index",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("memory_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("status", sa.String(length=20), nullable=False, server_default="active"),
            sa.Column("memory_type", sa.String(length=50), nullable=False, server_default="explicit"),
            sa.Column("scope", sa.String(length=40), nullable=False, server_default="career"),
            sa.Column("retrieval_text", sa.Text(), nullable=True),
            sa.Column("keywords", sa.JSON(), nullable=True),
            sa.Column("embedding", sa.JSON(), nullable=True),
            sa.Column("embedding_backend", sa.String(length=80), nullable=True),
            sa.Column("embedding_version", sa.String(length=80), nullable=True),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("source_memory_updated_at", sa.DateTime(), nullable=True),
            sa.Column("last_indexed_at", sa.DateTime(), nullable=False),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("memory_id"),
        )
        op.create_index("ix_agent_memory_vector_index_user_id", "agent_memory_vector_index", ["user_id"], unique=False)
        op.create_index("ix_agent_memory_vector_index_status", "agent_memory_vector_index", ["status"], unique=False)
        op.create_index(
            "idx_agent_memory_vector_user_status",
            "agent_memory_vector_index",
            ["user_id", "status"],
            unique=False,
        )
        op.create_index(
            "idx_agent_memory_vector_user_scope",
            "agent_memory_vector_index",
            ["user_id", "scope"],
            unique=False,
        )
        op.create_index("idx_agent_memory_vector_indexed", "agent_memory_vector_index", ["last_indexed_at"], unique=False)

    if bind.dialect.name == "postgresql" and sa.inspect(bind).has_table("agent_memory_vector_index"):
        op.execute("CREATE EXTENSION IF NOT EXISTS vector")
        op.execute("ALTER TABLE agent_memory_vector_index ADD COLUMN IF NOT EXISTS embedding_vector vector(1024)")
        op.execute(
            "CREATE INDEX IF NOT EXISTS idx_agent_memory_vector_embedding_ann "
            "ON agent_memory_vector_index USING ivfflat (embedding_vector vector_cosine_ops) WITH (lists = 100)"
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table("agent_memory_vector_index"):
        op.drop_table("agent_memory_vector_index")

    inspector = sa.inspect(bind)
    if inspector.has_table("agent_memory_jobs"):
        op.drop_table("agent_memory_jobs")

    inspector = sa.inspect(bind)
    if inspector.has_table("agent_memory_links") and _has_column(inspector, "agent_memory_links", "judge_source"):
        op.drop_column("agent_memory_links", "judge_source")
