"""Expand job long text fields.

Revision ID: 20260617_000001
Revises: 20260616_000002
Create Date: 2026-06-17
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import mysql


revision = "20260617_000001"
down_revision = "20260616_000002"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return column_name in {column["name"] for column in inspector.get_columns(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("jobs"):
        return

    for column_name, comment in (
        ("description", "职位描述(原始JD全文)"),
        ("company_intro", "公司简介"),
        ("job_requirements", "求职/申请要求"),
        ("job_responsibilities", "岗位工作内容/职责"),
        ("search_text", "搜索聚合文本"),
    ):
        inspector = sa.inspect(bind)
        if _has_column(inspector, "jobs", column_name):
            op.alter_column(
                "jobs",
                column_name,
                existing_type=sa.Text(),
                type_=sa.Text().with_variant(mysql.LONGTEXT(), "mysql"),
                existing_nullable=True,
                comment=comment,
                existing_comment=comment,
            )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("jobs"):
        return

    for column_name, comment in (
        ("description", "职位描述(原始JD全文)"),
        ("company_intro", "公司简介"),
        ("job_requirements", "求职/申请要求"),
        ("job_responsibilities", "岗位工作内容/职责"),
        ("search_text", "搜索聚合文本"),
    ):
        inspector = sa.inspect(bind)
        if _has_column(inspector, "jobs", column_name):
            op.alter_column(
                "jobs",
                column_name,
                existing_type=sa.Text().with_variant(mysql.LONGTEXT(), "mysql"),
                type_=sa.Text(),
                existing_nullable=True,
                comment=comment,
                existing_comment=comment,
            )
