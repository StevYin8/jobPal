"""add career_profile_data column

Revision ID: 20260104_000001
Revises: 20260103_000001
Create Date: 2026-01-04

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20260104_000001'
down_revision = '20260103_000001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Add career_profile_data column to users table
    op.add_column('users', sa.Column('career_profile_data', sa.Text(), nullable=True))


def downgrade() -> None:
    op.drop_column('users', 'career_profile_data')
