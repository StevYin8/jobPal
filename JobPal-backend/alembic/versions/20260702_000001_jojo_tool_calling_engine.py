"""Add Jojo tool calling engine tables.

Revision ID: 20260702_000001
Revises: 20260630_000001
Create Date: 2026-07-02
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260702_000001"
down_revision = "20260630_000001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table("ai_tools"):
        op.create_table(
            "ai_tools",
            sa.Column("id", sa.String(length=80), nullable=False),
            sa.Column("name", sa.String(length=128), nullable=False),
            sa.Column("version", sa.String(length=32), nullable=False),
            sa.Column("display_name", sa.String(length=128), nullable=True),
            sa.Column("description", sa.Text(), nullable=False),
            sa.Column("category", sa.String(length=64), nullable=True),
            sa.Column("owner", sa.String(length=64), nullable=True),
            sa.Column("status", sa.String(length=32), nullable=False, server_default="active"),
            sa.Column("risk_level", sa.String(length=16), nullable=False),
            sa.Column("side_effect_level", sa.String(length=32), nullable=False),
            sa.Column("requires_approval", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("timeout_ms", sa.Integer(), nullable=False, server_default="10000"),
            sa.Column("max_retries", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("cache_enabled", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("cache_ttl_seconds", sa.Integer(), nullable=True),
            sa.Column("input_schema", sa.JSON(), nullable=False),
            sa.Column("output_schema", sa.JSON(), nullable=True),
            sa.Column("examples", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("updated_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("name", "version", name="uq_ai_tools_name_version"),
        )
        op.create_index("idx_ai_tools_category_status", "ai_tools", ["category", "status"], unique=False)

    inspector = sa.inspect(bind)
    if not inspector.has_table("ai_tool_calls"):
        op.create_table(
            "ai_tool_calls",
            sa.Column("id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("conversation_id", sa.String(length=120), nullable=True),
            sa.Column("planner_run_id", sa.String(length=120), nullable=True),
            sa.Column("tool_name", sa.String(length=128), nullable=False),
            sa.Column("tool_version", sa.String(length=32), nullable=True),
            sa.Column("arguments", sa.JSON(), nullable=False),
            sa.Column("sanitized_arguments", sa.JSON(), nullable=True),
            sa.Column("status", sa.String(length=32), nullable=False),
            sa.Column("risk_level", sa.String(length=16), nullable=True),
            sa.Column("requires_approval", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("approval_status", sa.String(length=32), nullable=True),
            sa.Column("result", sa.JSON(), nullable=True),
            sa.Column("result_summary", sa.Text(), nullable=True),
            sa.Column("error_code", sa.String(length=64), nullable=True),
            sa.Column("error_message", sa.Text(), nullable=True),
            sa.Column("latency_ms", sa.Integer(), nullable=True),
            sa.Column("idempotency_key", sa.String(length=128), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.Column("started_at", sa.DateTime(), nullable=True),
            sa.Column("finished_at", sa.DateTime(), nullable=True),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"]),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_ai_tool_calls_user_id", "ai_tool_calls", ["user_id"], unique=False)
        op.create_index("ix_ai_tool_calls_conversation_id", "ai_tool_calls", ["conversation_id"], unique=False)
        op.create_index("ix_ai_tool_calls_planner_run_id", "ai_tool_calls", ["planner_run_id"], unique=False)
        op.create_index("idx_ai_tool_calls_user_created", "ai_tool_calls", ["user_id", "created_at"], unique=False)
        op.create_index("idx_ai_tool_calls_conversation", "ai_tool_calls", ["conversation_id"], unique=False)
        op.create_index("idx_ai_tool_calls_status", "ai_tool_calls", ["status"], unique=False)

    inspector = sa.inspect(bind)
    if not inspector.has_table("ai_tool_approvals"):
        op.create_table(
            "ai_tool_approvals",
            sa.Column("id", sa.String(length=80), nullable=False),
            sa.Column("tool_call_id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("status", sa.String(length=32), nullable=False),
            sa.Column("approval_message", sa.Text(), nullable=True),
            sa.Column("approved_at", sa.DateTime(), nullable=True),
            sa.Column("rejected_at", sa.DateTime(), nullable=True),
            sa.Column("expires_at", sa.DateTime(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["tool_call_id"], ["ai_tool_calls.id"]),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"]),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_ai_tool_approvals_tool_call_id", "ai_tool_approvals", ["tool_call_id"], unique=False)
        op.create_index("ix_ai_tool_approvals_user_id", "ai_tool_approvals", ["user_id"], unique=False)

    inspector = sa.inspect(bind)
    if not inspector.has_table("ai_agent_traces"):
        op.create_table(
            "ai_agent_traces",
            sa.Column("id", sa.String(length=80), nullable=False),
            sa.Column("user_id", sa.BigInteger(), nullable=False),
            sa.Column("conversation_id", sa.String(length=120), nullable=True),
            sa.Column("trace_type", sa.String(length=64), nullable=False),
            sa.Column("step_name", sa.String(length=128), nullable=True),
            sa.Column("input", sa.JSON(), nullable=True),
            sa.Column("output", sa.JSON(), nullable=True),
            sa.Column("metadata_json", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(["user_id"], ["users.id"]),
            sa.PrimaryKeyConstraint("id"),
        )
        op.create_index("ix_ai_agent_traces_user_id", "ai_agent_traces", ["user_id"], unique=False)
        op.create_index("ix_ai_agent_traces_conversation_id", "ai_agent_traces", ["conversation_id"], unique=False)
        op.create_index("idx_ai_agent_traces_user_created", "ai_agent_traces", ["user_id", "created_at"], unique=False)
        op.create_index("idx_ai_agent_traces_conversation", "ai_agent_traces", ["conversation_id"], unique=False)

    inspector = sa.inspect(bind)
    if not inspector.has_table("ai_tool_cache"):
        op.create_table(
            "ai_tool_cache",
            sa.Column("id", sa.String(length=80), nullable=False),
            sa.Column("tool_name", sa.String(length=128), nullable=False),
            sa.Column("input_hash", sa.String(length=128), nullable=False),
            sa.Column("result", sa.JSON(), nullable=False),
            sa.Column("expires_at", sa.DateTime(), nullable=False),
            sa.Column("created_at", sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("tool_name", "input_hash", name="uq_ai_tool_cache_tool_input"),
        )
        op.create_index("idx_ai_tool_cache_expires", "ai_tool_cache", ["expires_at"], unique=False)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    for table_name in (
        "ai_tool_cache",
        "ai_agent_traces",
        "ai_tool_approvals",
        "ai_tool_calls",
        "ai_tools",
    ):
        inspector = sa.inspect(bind)
        if inspector.has_table(table_name):
            op.drop_table(table_name)
