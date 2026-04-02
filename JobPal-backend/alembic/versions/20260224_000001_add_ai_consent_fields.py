"""Add ai_consent fields to users table.

Revision ID: 20260224_000001
Revises: 20260119_000001
Create Date: 2026-02-24

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = "20260224_000001"
down_revision = "20260119_000001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    context = op.get_context()
    if context.as_sql:
        op.add_column(
            "users",
            sa.Column("ai_consent", sa.Boolean(), nullable=False, server_default=sa.false())
        )
        op.add_column(
            "users",
            sa.Column("ai_consent_date", sa.DateTime(), nullable=True)
        )
        return

    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_columns = {column["name"] for column in inspector.get_columns("users")}

    if "ai_consent" not in existing_columns:
        op.add_column(
            "users",
            sa.Column("ai_consent", sa.Boolean(), nullable=False, server_default=sa.false())
        )
    if "ai_consent_date" not in existing_columns:
        op.add_column(
            "users",
            sa.Column("ai_consent_date", sa.DateTime(), nullable=True)
        )


def downgrade() -> None:
    context = op.get_context()
    if context.as_sql:
        op.drop_column("users", "ai_consent_date")
        op.drop_column("users", "ai_consent")
        return

    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_columns = {column["name"] for column in inspector.get_columns("users")}

    if "ai_consent_date" in existing_columns:
        op.drop_column("users", "ai_consent_date")
    if "ai_consent" in existing_columns:
        op.drop_column("users", "ai_consent")
