"""Add Jojo memory episodes and lifecycle metadata.

Revision ID: 20260629_000002
Revises: 20260629_000001
Create Date: 2026-06-29
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260629_000002"
down_revision = "20260629_000001"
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
            ("memory_level", sa.Column("memory_level", sa.String(length=40), nullable=False, server_default="long_term")),
            ("lifecycle_state", sa.Column("lifecycle_state", sa.String(length=40), nullable=False, server_default="generated")),
            ("parent_memory_id", sa.Column("parent_memory_id", sa.String(length=80), nullable=True)),
            ("version", sa.Column("version", sa.Integer(), nullable=False, server_default="1")),
            ("version_group_id", sa.Column("version_group_id", sa.String(length=80), nullable=True)),
            ("last_reinforced_at", sa.Column("last_reinforced_at", sa.DateTime(), nullable=True)),
        ]
        for column_name, column in columns:
            if not _has_column(inspector, "agent_memories", column_name):
                op.add_column("agent_memories", column)

        inspector = sa.inspect(bind)
        if not _has_index(inspector, "agent_memories", "idx_agent_memories_user_level"):
            op.create_index("idx_agent_memories_user_level", "agent_memories", ["user_id", "memory_level"], unique=False)

    if inspector.has_table("agent_memory_events"):
        event_columns = [
            ("correlation_id", sa.Column("correlation_id", sa.String(length=120), nullable=True)),
            ("episode_id", sa.Column("episode_id", sa.String(length=80), nullable=True)),
            ("schema_version", sa.Column("schema_version", sa.Integer(), nullable=False, server_default="1")),
        ]
        for column_name, column in event_columns:
            if not _has_column(inspector, "agent_memory_events", column_name):
                op.add_column("agent_memory_events", column)

        inspector = sa.inspect(bind)
        indexes = [
            ("ix_agent_memory_events_correlation_id", ["correlation_id"]),
            ("ix_agent_memory_events_episode_id", ["episode_id"]),
            ("idx_agent_memory_events_user_episode", ["user_id", "episode_id"]),
        ]
        for index_name, columns in indexes:
            if not _has_index(inspector, "agent_memory_events", index_name):
                op.create_index(index_name, "agent_memory_events", columns, unique=False)

    inspector = sa.inspect(bind)
    if not inspector.has_table("agent_memory_episodes"):
        op.create_table(
            "agent_memory_episodes",
            sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
            sa.Column("episode_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("session_id", sa.String(length=120), nullable=True),
            sa.Column("correlation_id", sa.String(length=120), nullable=True),
            sa.Column("episode_type", sa.String(length=80), nullable=False, server_default="career_activity"),
            sa.Column("title", sa.String(length=240), nullable=False, server_default="求职活动"),
            sa.Column("summary", sa.Text(), nullable=True),
            sa.Column("status", sa.String(length=40), nullable=False, server_default="open"),
            sa.Column("source", sa.String(length=80), nullable=False, server_default="system"),
            sa.Column("event_ids", sa.JSON(), nullable=True),
            sa.Column("subject_ids", sa.JSON(), nullable=True),
            sa.Column("signals_json", sa.JSON(), nullable=True),
            sa.Column("privacy_level", sa.String(length=40), nullable=False, server_default="normal"),
            sa.Column("importance", sa.Float(), nullable=False, server_default="0.3"),
            sa.Column("memory_strength", sa.Float(), nullable=False, server_default="0.5"),
            sa.Column("start_at", sa.DateTime(), nullable=False),
            sa.Column("end_at", sa.DateTime(), nullable=False),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("episode_id"),
        )
        op.create_index("ix_agent_memory_episodes_user_id", "agent_memory_episodes", ["user_id"], unique=False)
        op.create_index("ix_agent_memory_episodes_session_id", "agent_memory_episodes", ["session_id"], unique=False)
        op.create_index("ix_agent_memory_episodes_correlation_id", "agent_memory_episodes", ["correlation_id"], unique=False)
        op.create_index("idx_agent_memory_episodes_user_type", "agent_memory_episodes", ["user_id", "episode_type"], unique=False)
        op.create_index("idx_agent_memory_episodes_user_status", "agent_memory_episodes", ["user_id", "status"], unique=False)
        op.create_index("idx_agent_memory_episodes_user_time", "agent_memory_episodes", ["user_id", "end_at"], unique=False)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table("agent_memory_episodes"):
        op.drop_table("agent_memory_episodes")

    inspector = sa.inspect(bind)
    if inspector.has_table("agent_memory_events"):
        existing_indexes = {index.get("name") for index in inspector.get_indexes("agent_memory_events")}
        for index_name in (
            "idx_agent_memory_events_user_episode",
            "ix_agent_memory_events_episode_id",
            "ix_agent_memory_events_correlation_id",
        ):
            if index_name in existing_indexes:
                op.drop_index(index_name, table_name="agent_memory_events")
        for column_name in ("schema_version", "episode_id", "correlation_id"):
            if _has_column(inspector, "agent_memory_events", column_name):
                op.drop_column("agent_memory_events", column_name)

    inspector = sa.inspect(bind)
    if inspector.has_table("agent_memories"):
        existing_indexes = {index.get("name") for index in inspector.get_indexes("agent_memories")}
        if "idx_agent_memories_user_level" in existing_indexes:
            op.drop_index("idx_agent_memories_user_level", table_name="agent_memories")
        for column_name in (
            "last_reinforced_at",
            "version_group_id",
            "version",
            "parent_memory_id",
            "lifecycle_state",
            "memory_level",
        ):
            if _has_column(inspector, "agent_memories", column_name):
                op.drop_column("agent_memories", column_name)
