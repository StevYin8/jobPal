"""Add resume content hash for upload deduplication.

Revision ID: 20260616_000002
Revises: 20260616_000001
Create Date: 2026-06-16
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260616_000002"
down_revision = "20260616_000001"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return column_name in {column["name"] for column in inspector.get_columns(table_name)}


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return index_name in {index["name"] for index in inspector.get_indexes(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("user_resumes"):
        return

    if not _has_column(inspector, "user_resumes", "content_sha256"):
        op.add_column(
            "user_resumes",
            sa.Column("content_sha256", sa.String(length=64), nullable=True, comment="文件内容SHA256"),
        )
    if not _has_index(inspector, "user_resumes", "idx_user_resumes_user_sha256"):
        op.create_index(
            "idx_user_resumes_user_sha256",
            "user_resumes",
            ["user_id", "content_sha256"],
            unique=False,
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("user_resumes"):
        return

    if _has_index(inspector, "user_resumes", "idx_user_resumes_user_sha256"):
        op.drop_index("idx_user_resumes_user_sha256", table_name="user_resumes")
    if _has_column(inspector, "user_resumes", "content_sha256"):
        op.drop_column("user_resumes", "content_sha256")
