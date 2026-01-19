"""Add application_url field to jobs table.

Revision ID: 20260119_000001
Revises: 20260113_000001
Create Date: 2026-01-19

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20260119_000001'
down_revision = '20260113_000001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # 只添加缺失的 application_url 字段
    # 其他联系方式字段已经在数据库中存在
    op.add_column('jobs', sa.Column('application_url', sa.String(1024), nullable=True, comment='官方投递链接'))


def downgrade() -> None:
    # 删除 application_url 字段
    op.drop_column('jobs', 'application_url')
