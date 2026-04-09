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


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return any(column.get('name') == column_name for column in inspector.get_columns(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table('jobs') and not _has_column(inspector, 'jobs', 'application_url'):
        op.add_column('jobs', sa.Column('application_url', sa.String(1024), nullable=True, comment='官方投递链接'))


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table('jobs') and _has_column(inspector, 'jobs', 'application_url'):
        op.drop_column('jobs', 'application_url')
