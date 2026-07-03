"""Add Jojo generated artifact table.

Revision ID: 20260703_000001
Revises: 20260702_000001
Create Date: 2026-07-03
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260703_000001"
down_revision = "20260702_000001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table("ai_generated_artifacts"):
        op.create_table(
            "ai_generated_artifacts",
            sa.Column("id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("conversation_id", sa.String(length=120), nullable=True),
            sa.Column("artifact_type", sa.String(length=64), nullable=False),
            sa.Column("title", sa.String(length=255), nullable=False),
            sa.Column("status", sa.String(length=32), nullable=False, server_default="draft"),
            sa.Column("payload", sa.JSON(), nullable=False),
            sa.Column("source_tool_call_id", sa.String(length=80), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["source_tool_call_id"], ["ai_tool_calls.id"]),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"]),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_ai_generated_artifacts_user_id", "ai_generated_artifacts", ["user_id"], unique=False)
        op.create_index("ix_ai_generated_artifacts_conversation_id", "ai_generated_artifacts", ["conversation_id"], unique=False)
        op.create_index("ix_ai_generated_artifacts_artifact_type", "ai_generated_artifacts", ["artifact_type"], unique=False)
        op.create_index("ix_ai_generated_artifacts_source_tool_call_id", "ai_generated_artifacts", ["source_tool_call_id"], unique=False)
        op.create_index(
            "idx_ai_generated_artifacts_user_type",
            "ai_generated_artifacts",
            ["user_id", "artifact_type"],
            unique=False,
        )
        op.create_index(
            "idx_ai_generated_artifacts_user_created",
            "ai_generated_artifacts",
            ["user_id", "created_at"],
            unique=False,
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if inspector.has_table("ai_generated_artifacts"):
        op.drop_table("ai_generated_artifacts")
