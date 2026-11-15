"""Durable Jojo runs and run-scoped operation identities.

Revision ID: 20261113_000001
Revises: 20260703_000002
"""
from alembic import op
import sqlalchemy as sa

revision = "20261113_000001"
down_revision = "20260703_000002"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "agent_runs",
        sa.Column("id", sa.String(80), primary_key=True),
        sa.Column("user_id", sa.BigInteger(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("active_user_id", sa.BigInteger(), nullable=True, unique=True),
        sa.Column("task_id", sa.String(80), nullable=False),
        sa.Column("conversation_id", sa.String(120), nullable=False),
        sa.Column("client_request_id", sa.String(120), nullable=False),
        sa.Column("request_hash", sa.String(64), nullable=False),
        sa.Column("task_type", sa.String(64), nullable=False),
        sa.Column("status", sa.String(32), nullable=False),
        sa.Column("phase", sa.String(32), nullable=False),
        sa.Column("reason_code", sa.String(64)),
        sa.Column("state_version", sa.Integer(), nullable=False),
        sa.Column("plan_version", sa.Integer(), nullable=False),
        sa.Column("control_epoch", sa.Integer(), nullable=False),
        sa.Column("last_event_seq", sa.Integer(), nullable=False),
        sa.Column("goal_json", sa.JSON(), nullable=False),
        sa.Column("input_refs", sa.JSON(), nullable=False),
        sa.Column("source_manifest", sa.JSON(), nullable=False),
        sa.Column("plan_json", sa.JSON(), nullable=False),
        sa.Column("facts_json", sa.JSON(), nullable=False),
        sa.Column("waiting_json", sa.JSON()),
        sa.Column("checkpoint_json", sa.JSON(), nullable=False),
        sa.Column("artifact_refs", sa.JSON(), nullable=False),
        sa.Column("verification_json", sa.JSON()),
        sa.Column("budget_json", sa.JSON(), nullable=False),
        sa.Column("usage_json", sa.JSON(), nullable=False),
        sa.Column("release_manifest", sa.JSON(), nullable=False),
        sa.Column("next_attempt_at", sa.DateTime(), nullable=False),
        sa.Column("lease_owner", sa.String(120)),
        sa.Column("lease_token", sa.String(80)),
        sa.Column("lease_expires_at", sa.DateTime()),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.Column("finished_at", sa.DateTime()),
        sa.UniqueConstraint("user_id", "client_request_id", name="uq_agent_run_request"),
    )
    op.create_index("idx_agent_run_user_status", "agent_runs", ["user_id", "status"])
    op.create_index("idx_agent_run_ready", "agent_runs", ["status", "next_attempt_at"])
    op.create_table(
        "agent_run_events",
        sa.Column("id", sa.String(80), primary_key=True),
        sa.Column("run_id", sa.String(80), sa.ForeignKey("agent_runs.id"), nullable=False),
        sa.Column("seq", sa.Integer(), nullable=False),
        sa.Column("event_type", sa.String(64), nullable=False),
        sa.Column("request_id", sa.String(120)),
        sa.Column("request_hash", sa.String(64)),
        sa.Column("payload_json", sa.JSON(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.UniqueConstraint("run_id", "seq", name="uq_agent_run_event_seq"),
        sa.UniqueConstraint("run_id", "request_id", name="uq_agent_run_event_request"),
    )
    for table in ("ai_tool_calls", "ai_generated_artifacts"):
        op.add_column(table, sa.Column("run_id", sa.String(80), nullable=True))
        op.add_column(table, sa.Column("operation_id", sa.String(80), nullable=True))
        op.create_index("ix_" + table + "_run_id", table, ["run_id"])
        op.create_index("uq_" + table + "_operation", table, ["operation_id"], unique=True)


def downgrade():
    for table in ("ai_generated_artifacts", "ai_tool_calls"):
        op.drop_index("uq_" + table + "_operation", table_name=table)
        op.drop_index("ix_" + table + "_run_id", table_name=table)
        with op.batch_alter_table(table) as batch:
            batch.drop_column("operation_id")
            batch.drop_column("run_id")
    op.drop_table("agent_run_events")
    op.drop_table("agent_runs")
