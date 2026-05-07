"""Add resume_library_data field to users table.

Revision ID: 20260506_000001
Revises: 20260413_000001
Create Date: 2026-05-06

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = "20260506_000001"
down_revision = "20260413_000001"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return any(column.get("name") == column_name for column in inspector.get_columns(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table("users") and not _has_column(inspector, "users", "resume_library_data"):
        op.add_column("users", sa.Column("resume_library_data", sa.Text(), nullable=True, comment="JSON存储账号级简历库（含文件内容）"))


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table("users") and _has_column(inspector, "users", "resume_library_data"):
        op.drop_column("users", "resume_library_data")
