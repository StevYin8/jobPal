"""Add resume profile sync metadata fields.

Revision ID: 20260616_000001
Revises: 20260615_000002
Create Date: 2026-06-16
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260616_000001"
down_revision = "20260615_000002"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return column_name in {column["name"] for column in inspector.get_columns(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("user_resumes"):
        return

    columns = [
        ("detected_language", sa.Column("detected_language", sa.String(length=20), nullable=True, comment="识别语言: zh, en, bilingual")),
        ("tags_json", sa.Column("tags_json", sa.Text(), nullable=True, comment="简历标签JSON")),
        ("profile_synced_at", sa.Column("profile_synced_at", sa.DateTime(), nullable=True, comment="同步到职业档案时间")),
    ]
    for column_name, column in columns:
        if not _has_column(inspector, "user_resumes", column_name):
            op.add_column("user_resumes", column)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("user_resumes"):
        return

    for column_name in ("profile_synced_at", "tags_json", "detected_language"):
        if _has_column(inspector, "user_resumes", column_name):
            op.drop_column("user_resumes", column_name)
