"""add job_intention_detail field to users table

Revision ID: 20241217_000001
Revises: 20241216_000003_add_user_profile_fields
Create Date: 2024-12-17

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20241217_000001'
down_revision = '20241216_000003_add_user_profile_fields'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('users', sa.Column('job_intention_detail', sa.Text(), nullable=True))


def downgrade():
    op.drop_column('users', 'job_intention_detail')
