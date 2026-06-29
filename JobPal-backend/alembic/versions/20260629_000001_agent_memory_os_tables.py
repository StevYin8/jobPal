"""Add Jojo Memory OS event, note metadata, links, and audit tables.

Revision ID: 20260629_000001
Revises: 20260626_000001
Create Date: 2026-06-29
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260629_000001"
down_revision = "20260626_000001"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return column_name in {column["name"] for column in inspector.get_columns(table_name)}


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return index_name in {index.get("name") for index in inspector.get_indexes(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table("agent_memories"):
        columns = [
            ("source_event_ids", sa.Column("source_event_ids", sa.JSON(), nullable=True)),
            ("summary", sa.Column("summary", sa.Text(), nullable=True)),
            ("keywords", sa.Column("keywords", sa.JSON(), nullable=True)),
            ("tags", sa.Column("tags", sa.JSON(), nullable=True)),
            ("importance", sa.Column("importance", sa.Float(), nullable=False, server_default="0.5")),
            ("memory_strength", sa.Column("memory_strength", sa.Float(), nullable=False, server_default="0.5")),
            ("retention_policy", sa.Column("retention_policy", sa.String(length=40), nullable=False, server_default="standard")),
        ]
        for column_name, column in columns:
            if not _has_column(inspector, "agent_memories", column_name):
                op.add_column("agent_memories", column)

        inspector = sa.inspect(bind)
        if not _has_index(inspector, "agent_memories", "idx_agent_memories_user_key"):
            op.create_index("idx_agent_memories_user_key", "agent_memories", ["user_id", "key"], unique=False)

    if not inspector.has_table("agent_memory_events"):
        op.create_table(
            "agent_memory_events",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("event_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("session_id", sa.String(length=120), nullable=True),
            sa.Column("event_type", sa.String(length=80), nullable=False),
            sa.Column("subject_type", sa.String(length=60), nullable=True),
            sa.Column("subject_id", sa.String(length=120), nullable=True),
            sa.Column("source", sa.String(length=80), nullable=False, server_default="client"),
            sa.Column("text", sa.Text(), nullable=True),
            sa.Column("payload_json", sa.JSON(), nullable=True),
            sa.Column("privacy_level", sa.String(length=40), nullable=False, server_default="normal"),
            sa.Column("retention_policy", sa.String(length=40), nullable=False, server_default="standard"),
            sa.Column("importance", sa.Float(), nullable=False, server_default="0.3"),
            sa.Column("embedding", sa.JSON(), nullable=True),
            sa.Column("occurred_at", sa.DateTime(), nullable=False),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("event_id"),
        )
        op.create_index("ix_agent_memory_events_user_id", "agent_memory_events", ["user_id"], unique=False)
        op.create_index("ix_agent_memory_events_session_id", "agent_memory_events", ["session_id"], unique=False)
        op.create_index("idx_agent_memory_events_user_type", "agent_memory_events", ["user_id", "event_type"], unique=False)
        op.create_index("idx_agent_memory_events_user_time", "agent_memory_events", ["user_id", "occurred_at"], unique=False)
        op.create_index("idx_agent_memory_events_subject", "agent_memory_events", ["subject_type", "subject_id"], unique=False)

    inspector = sa.inspect(bind)
    if not inspector.has_table("agent_memory_links"):
        op.create_table(
            "agent_memory_links",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("link_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("from_memory_id", sa.String(length=80), nullable=False),
            sa.Column("to_memory_id", sa.String(length=80), nullable=False),
            sa.Column("relation_type", sa.String(length=40), nullable=False, server_default="same_topic"),
            sa.Column("weight", sa.Float(), nullable=False, server_default="0.5"),
            sa.Column("reason", sa.Text(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("link_id"),
        )
        op.create_index("ix_agent_memory_links_user_id", "agent_memory_links", ["user_id"], unique=False)
        op.create_index("ix_agent_memory_links_from_memory_id", "agent_memory_links", ["from_memory_id"], unique=False)
        op.create_index("ix_agent_memory_links_to_memory_id", "agent_memory_links", ["to_memory_id"], unique=False)
        op.create_index("idx_agent_memory_links_user_from", "agent_memory_links", ["user_id", "from_memory_id"], unique=False)
        op.create_index("idx_agent_memory_links_user_to", "agent_memory_links", ["user_id", "to_memory_id"], unique=False)

    inspector = sa.inspect(bind)
    if not inspector.has_table("agent_memory_audit_logs"):
        op.create_table(
            "agent_memory_audit_logs",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("audit_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("memory_id", sa.String(length=80), nullable=True),
            sa.Column("event_id", sa.String(length=80), nullable=True),
            sa.Column("operation", sa.String(length=60), nullable=False),
            sa.Column("actor", sa.String(length=60), nullable=False, server_default="system"),
            sa.Column("reason", sa.Text(), nullable=True),
            sa.Column("before_json", sa.JSON(), nullable=True),
            sa.Column("after_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("audit_id"),
        )
        op.create_index("ix_agent_memory_audit_logs_user_id", "agent_memory_audit_logs", ["user_id"], unique=False)
        op.create_index("ix_agent_memory_audit_logs_memory_id", "agent_memory_audit_logs", ["memory_id"], unique=False)
        op.create_index("ix_agent_memory_audit_logs_event_id", "agent_memory_audit_logs", ["event_id"], unique=False)
        op.create_index("idx_agent_memory_audit_user_operation", "agent_memory_audit_logs", ["user_id", "operation"], unique=False)
        op.create_index("idx_agent_memory_audit_created", "agent_memory_audit_logs", ["created_at"], unique=False)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    for table_name in ("agent_memory_audit_logs", "agent_memory_links", "agent_memory_events"):
        if inspector.has_table(table_name):
            op.drop_table(table_name)

    inspector = sa.inspect(bind)
    if inspector.has_table("agent_memories"):
        existing_indexes = {index.get("name") for index in inspector.get_indexes("agent_memories")}
        if "idx_agent_memories_user_key" in existing_indexes:
            op.drop_index("idx_agent_memories_user_key", table_name="agent_memories")
        for column_name in (
            "retention_policy",
            "memory_strength",
            "importance",
            "tags",
            "keywords",
            "summary",
            "source_event_ids",
        ):
            if _has_column(inspector, "agent_memories", column_name):
                op.drop_column("agent_memories", column_name)
