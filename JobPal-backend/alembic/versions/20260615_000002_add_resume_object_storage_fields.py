"""Add object storage fields to user resumes.

Revision ID: 20260615_000002
Revises: 20260615_000001
Create Date: 2026-06-15

"""
from alembic import op
import sqlalchemy as sa


revision = "20260615_000002"
down_revision = "20260615_000001"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return any(column.get("name") == column_name for column in inspector.get_columns(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table("user_resumes"):
        return

    optional_columns = [
        ("file_size_bytes", sa.Column("file_size_bytes", sa.BigInteger(), nullable=True, comment="文件大小（字节）")),
        ("original_file_name", sa.Column("original_file_name", sa.String(length=255), nullable=True, comment="原始文件名")),
        ("content_type", sa.Column("content_type", sa.String(length=120), nullable=True, comment="MIME类型")),
        ("storage_provider", sa.Column("storage_provider", sa.String(length=30), nullable=True, comment="存储提供方: oss")),
        ("storage_bucket", sa.Column("storage_bucket", sa.String(length=255), nullable=True, comment="对象存储Bucket")),
        ("storage_region", sa.Column("storage_region", sa.String(length=80), nullable=True, comment="对象存储地域")),
        ("storage_endpoint", sa.Column("storage_endpoint", sa.String(length=255), nullable=True, comment="对象存储Endpoint")),
        ("object_key", sa.Column("object_key", sa.String(length=1024), nullable=True, comment="对象存储Key")),
    ]

    for column_name, column in optional_columns:
        inspector = sa.inspect(bind)
        if not _has_column(inspector, "user_resumes", column_name):
            op.add_column("user_resumes", column)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table("user_resumes"):
        return

    for column_name in [
        "object_key",
        "storage_endpoint",
        "storage_region",
        "storage_bucket",
        "storage_provider",
        "content_type",
        "original_file_name",
        "file_size_bytes",
    ]:
        inspector = sa.inspect(bind)
        if _has_column(inspector, "user_resumes", column_name):
            op.drop_column("user_resumes", column_name)
