"""Add category to company profiles.

Revision ID: 20260618_000001
Revises: 20260617_000002
Create Date: 2026-06-18
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260618_000001"
down_revision = "20260617_000002"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return column_name in {column["name"] for column in inspector.get_columns(table_name)}


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return index_name in {index["name"] for index in inspector.get_indexes(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("company_profiles"):
        return

    if not _has_column(inspector, "company_profiles", "category"):
        op.add_column(
            "company_profiles",
            sa.Column(
                "category",
                sa.String(length=50),
                nullable=True,
                comment="公司分类: state_owned/internet/ai/auto/real_estate/foreign等",
            ),
        )

    inspector = sa.inspect(bind)
    if not _has_index(inspector, "company_profiles", "idx_company_profiles_category"):
        op.create_index("idx_company_profiles_category", "company_profiles", ["category"], unique=False)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("company_profiles"):
        return
    if _has_index(inspector, "company_profiles", "idx_company_profiles_category"):
        op.drop_index("idx_company_profiles_category", table_name="company_profiles")
    inspector = sa.inspect(bind)
    if _has_column(inspector, "company_profiles", "category"):
        op.drop_column("company_profiles", "category")
