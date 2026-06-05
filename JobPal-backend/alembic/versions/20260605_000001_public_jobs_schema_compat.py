"""Backfill public jobs schema compatibility.

Revision ID: 20260605_000001
Revises: 20260506_000001
Create Date: 2026-06-05

"""
from alembic import op
import sqlalchemy as sa


revision = "20260605_000001"
down_revision = "20260506_000001"
branch_labels = None
depends_on = None


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return any(column.get("name") == column_name for column in inspector.get_columns(table_name))


def _column_type(inspector, table_name: str, column_name: str) -> str:
    for column in inspector.get_columns(table_name):
        if column.get("name") == column_name:
            return str(column.get("type", "")).upper()
    return ""


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return any(index.get("name") == index_name for index in inspector.get_indexes(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table("jobs"):
        return

    # Fields used by the public job detail/list responses. Some were previously
    # added only by hand-written SQL files, so ECS deployments that only run
    # Alembic can drift from the SQLAlchemy model.
    optional_columns = [
        ("contact_email", sa.Column("contact_email", sa.String(length=255), nullable=True, comment="联系邮箱")),
        ("contact_phone", sa.Column("contact_phone", sa.String(length=50), nullable=True, comment="联系电话")),
        ("contact_wechat", sa.Column("contact_wechat", sa.String(length=100), nullable=True, comment="微信号")),
        ("company_address", sa.Column("company_address", sa.String(length=500), nullable=True, comment="公司地址")),
        ("application_url", sa.Column("application_url", sa.String(length=1024), nullable=True, comment="官方投递链接")),
        ("company_intro", sa.Column("company_intro", sa.Text(), nullable=True, comment="公司简介")),
        ("job_requirements", sa.Column("job_requirements", sa.Text(), nullable=True, comment="求职/申请要求")),
        ("job_responsibilities", sa.Column("job_responsibilities", sa.Text(), nullable=True, comment="岗位工作内容/职责")),
        ("title_normalized", sa.Column("title_normalized", sa.String(length=255), nullable=True, comment="标准化职位名称")),
        ("company_normalized", sa.Column("company_normalized", sa.String(length=255), nullable=True, comment="标准化公司名称")),
        ("search_text", sa.Column("search_text", sa.Text(), nullable=True, comment="搜索聚合文本")),
        ("search_quality_score", sa.Column("search_quality_score", sa.Float(), nullable=False, server_default="0", comment="搜索质量分")),
    ]

    for column_name, column in optional_columns:
        inspector = sa.inspect(bind)
        if not _has_column(inspector, "jobs", column_name):
            op.add_column("jobs", column)

    inspector = sa.inspect(bind)
    if _has_column(inspector, "jobs", "city") and "JSON" not in _column_type(inspector, "jobs", "city"):
        if _has_index(inspector, "jobs", "idx_jobs_city_source"):
            op.drop_index("idx_jobs_city_source", table_name="jobs")

        op.add_column("jobs", sa.Column("city_json", sa.JSON(), nullable=True, comment="工作城市(JSON数组，最多5个)"))
        op.execute(
            """
            UPDATE jobs
            SET city_json = CASE
                WHEN city IS NULL OR city = '' THEN NULL
                WHEN JSON_VALID(city) THEN city
                ELSE JSON_ARRAY(city)
            END
            """
        )
        op.drop_column("jobs", "city")
        op.alter_column("jobs", "city_json", new_column_name="city", existing_type=sa.JSON())

    inspector = sa.inspect(bind)
    if _has_column(inspector, "jobs", "title_normalized") and not _has_index(inspector, "jobs", "idx_jobs_title_normalized"):
        op.create_index("idx_jobs_title_normalized", "jobs", ["title_normalized"], unique=False)
    if _has_column(inspector, "jobs", "company_normalized") and not _has_index(inspector, "jobs", "idx_jobs_company_normalized"):
        op.create_index("idx_jobs_company_normalized", "jobs", ["company_normalized"], unique=False)
    if _has_column(inspector, "jobs", "search_quality_score") and not _has_index(inspector, "jobs", "idx_jobs_search_quality_score"):
        op.create_index("idx_jobs_search_quality_score", "jobs", ["search_quality_score"], unique=False)


def downgrade() -> None:
    # This migration is a production compatibility backfill. Downgrading would
    # risk dropping live public job data fields, so it is intentionally no-op.
    pass
