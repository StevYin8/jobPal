"""Add company profiles table.

Revision ID: 20260617_000002
Revises: 20260617_000001
Create Date: 2026-06-17
"""
from __future__ import annotations

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import mysql


revision = "20260617_000002"
down_revision = "20260617_000001"
branch_labels = None
depends_on = None


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return index_name in {index["name"] for index in inspector.get_indexes(table_name)}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if not inspector.has_table("company_profiles"):
        op.create_table(
            "company_profiles",
            sa.Column("id", sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column("company_id", sa.String(length=100), nullable=False, comment="JobPal公司ID"),
            sa.Column("company_name", sa.String(length=255), nullable=False, comment="公司中文/展示名称"),
            sa.Column("company_name_en", sa.String(length=255), nullable=True, comment="公司英文名"),
            sa.Column("category", sa.String(length=50), nullable=True, comment="公司分类: state_owned/internet/ai/auto/real_estate/foreign等"),
            sa.Column("title", sa.String(length=255), nullable=True, comment="画像标题"),
            sa.Column("description", sa.Text().with_variant(mysql.LONGTEXT(), "mysql"), nullable=True, comment="公司简介"),
            sa.Column("image_url", sa.String(length=2048), nullable=True, comment="公司Logo URL"),
            sa.Column("image_source", sa.String(length=100), nullable=True, comment="Logo来源类型"),
            sa.Column("source_url", sa.String(length=2048), nullable=True, comment="简介来源页面"),
            sa.Column("source_label", sa.String(length=100), nullable=True, comment="来源展示名"),
            sa.Column("confidence", sa.String(length=30), nullable=False, server_default="low", comment="可信度: high/medium/low"),
            sa.Column("status", sa.String(length=30), nullable=False, server_default="pending", comment="状态: pending/ok/unavailable/failed"),
            sa.Column("review_status", sa.String(length=30), nullable=False, server_default="auto", comment="审核状态: auto/approved/rejected"),
            sa.Column("error_message", sa.Text(), nullable=True, comment="最近抓取错误"),
            sa.Column("raw_payload", sa.JSON(), nullable=True, comment="抓取原始结构化数据"),
            sa.Column("fetched_at", sa.DateTime(timezone=True), nullable=True, comment="最近抓取时间"),
            sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True, comment="缓存过期时间"),
            sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=True, comment="创建时间"),
            sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=True, comment="更新时间"),
            sa.PrimaryKeyConstraint("id"),
            sa.UniqueConstraint("company_id"),
        )

    inspector = sa.inspect(bind)
    for index_name, columns in (
        ("idx_company_profiles_company_id", ["company_id"]),
        ("idx_company_profiles_status", ["status"]),
        ("idx_company_profiles_expires_at", ["expires_at"]),
        ("idx_company_profiles_review_status", ["review_status"]),
        ("idx_company_profiles_category", ["category"]),
    ):
        if not _has_index(inspector, "company_profiles", index_name):
            op.create_index(index_name, "company_profiles", columns, unique=False)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if inspector.has_table("company_profiles"):
        op.drop_table("company_profiles")
