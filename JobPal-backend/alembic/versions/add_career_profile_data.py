"""add career_profile_data column

Revision ID: add_career_profile
Revises: 
Create Date: 2026-01-03

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'add_career_profile'
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Add career_profile_data column to users table
    op.add_column('users', sa.Column('career_profile_data', sa.Text(), nullable=True))


def downgrade() -> None:
    op.drop_column('users', 'career_profile_data')
