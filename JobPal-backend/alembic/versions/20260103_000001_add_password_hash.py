"""add password_hash to users

Revision ID: 20260103_000001
Revises: 20241217_000003
Create Date: 2026-01-03

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20260103_000001'
down_revision = '20241217_000003'
branch_labels = None
depends_on = None


def upgrade():
    # Add password_hash column to users table
    op.add_column('users', sa.Column('password_hash', sa.String(256), nullable=True))


def downgrade():
    # Remove password_hash column from users table
    op.drop_column('users', 'password_hash')
