"""Add email and job_intention fields to users table

Revision ID: 20241216_000003
Revises: 20241216_000002
Create Date: 2024-12-16

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '20241216_000003'
down_revision = '20241216_000002'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Add email and job_intention columns
    op.add_column('users', sa.Column('email', sa.String(128), nullable=True))
    op.add_column('users', sa.Column('job_intention', sa.String(128), nullable=True))


def downgrade() -> None:
    op.drop_column('users', 'job_intention')
    op.drop_column('users', 'email')
