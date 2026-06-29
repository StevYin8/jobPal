"""Expand agent memory governance fields.

Revision ID: 20260626_000001
Revises: 20260618_000001
Create Date: 2026-06-26
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260626_000001"
down_revision = "20260618_000001"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return column_name in {column["name"] for column in inspector.get_columns(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("agent_memories"):
        return

    columns = [
        ("scope", sa.Column("scope", sa.String(length=40), nullable=False, server_default="career")),
        ("source_refs", sa.Column("source_refs", sa.JSON(), nullable=True)),
        ("valid_until", sa.Column("valid_until", sa.DateTime(), nullable=True)),
        ("last_used_at", sa.Column("last_used_at", sa.DateTime(), nullable=True)),
        ("use_count", sa.Column("use_count", sa.Integer(), nullable=False, server_default="0")),
        ("embedding", sa.Column("embedding", sa.JSON(), nullable=True)),
        ("canonical_field", sa.Column("canonical_field", sa.String(length=120), nullable=True)),
        ("supersedes_memory_id", sa.Column("supersedes_memory_id", sa.String(length=80), nullable=True)),
    ]
    for column_name, column in columns:
        if not _has_column(inspector, "agent_memories", column_name):
            op.add_column("agent_memories", column)

    inspector = sa.inspect(bind)
    existing_indexes = {index.get("name") for index in inspector.get_indexes("agent_memories")}
    if "idx_agent_memories_user_status_scope" not in existing_indexes:
        op.create_index(
            "idx_agent_memories_user_status_scope",
            "agent_memories",
            ["user_id", "status", "scope"],
            unique=False,
        )
    if "idx_agent_memories_valid_until" not in existing_indexes:
        op.create_index("idx_agent_memories_valid_until", "agent_memories", ["valid_until"], unique=False)
    if "idx_agent_memories_canonical_field" not in existing_indexes:
        op.create_index("idx_agent_memories_canonical_field", "agent_memories", ["canonical_field"], unique=False)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("agent_memories"):
        return

    existing_indexes = {index.get("name") for index in inspector.get_indexes("agent_memories")}
    for index_name in (
        "idx_agent_memories_canonical_field",
        "idx_agent_memories_valid_until",
        "idx_agent_memories_user_status_scope",
    ):
        if index_name in existing_indexes:
            op.drop_index(index_name, table_name="agent_memories")

    for column_name in (
        "supersedes_memory_id",
        "canonical_field",
        "embedding",
        "use_count",
        "last_used_at",
        "valid_until",
        "source_refs",
        "scope",
    ):
        if _has_column(inspector, "agent_memories", column_name):
            op.drop_column("agent_memories", column_name)
