"""Add Huawei Account login fields

Revision ID: 20241216_000000
Revises: 20241205_000001
Create Date: 2024-12-16

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '20241216_000000'
down_revision = '20241205_000001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Add Huawei Account login fields
    op.add_column('users', sa.Column('huawei_open_id', sa.String(128), nullable=True))
    op.add_column('users', sa.Column('huawei_union_id', sa.String(128), nullable=True))
    
    # Create unique index on huawei_open_id
    op.create_index('idx_users_huawei_open_id', 'users', ['huawei_open_id'], unique=True)


def downgrade() -> None:
    # Remove index and columns
    op.drop_index('idx_users_huawei_open_id', table_name='users')
    op.drop_column('users', 'huawei_union_id')
    op.drop_column('users', 'huawei_open_id')
