"""add salary currency field

Revision ID: add_salary_currency
Revises: 
Create Date: 2026-01-19 18:10:00.000000

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'add_salary_currency'
down_revision = None  # 设置为你的最新 revision
branch_labels = None
depends_on = None


def upgrade():
    # 添加 salary_currency 字段
    op.add_column('jobs', sa.Column('salary_currency', sa.String(10), nullable=True, server_default='CNY', comment='薪资货币(CNY/USD/EUR等)'))


def downgrade():
    op.drop_column('jobs', 'salary_currency')
