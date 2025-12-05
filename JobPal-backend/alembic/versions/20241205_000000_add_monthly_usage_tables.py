"""Add monthly usage and persona usage tracking tables

Revision ID: 0002
Revises: 0001
Create Date: 2024-12-05

Changes:
- Add persona_type column to ai_logs table
- Create ai_usage_monthly table for monthly token aggregation
- Create ai_persona_usage_monthly table for persona usage tracking
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '0002'
down_revision: Union[str, None] = '0001'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Add persona_type column to ai_logs table
    op.add_column('ai_logs', sa.Column('persona_type', sa.String(length=32), nullable=True))
    
    # Create ai_usage_monthly table
    op.create_table(
        'ai_usage_monthly',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.BigInteger(), nullable=False),
        sa.Column('year_month', sa.String(length=7), nullable=False),  # Format: "2024-12"
        sa.Column('total_calls', sa.Integer(), nullable=False, default=0),
        sa.Column('tokens_input', sa.Integer(), nullable=False, default=0),
        sa.Column('tokens_output', sa.Integer(), nullable=False, default=0),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.Column('updated_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('user_id', 'year_month', name='uniq_user_month')
    )
    op.create_index('idx_usage_monthly_user', 'ai_usage_monthly', ['user_id'], unique=False)
    op.create_index('idx_usage_monthly_year_month', 'ai_usage_monthly', ['year_month'], unique=False)
    
    # Create ai_persona_usage_monthly table
    op.create_table(
        'ai_persona_usage_monthly',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.BigInteger(), nullable=False),
        sa.Column('persona_type', sa.String(length=32), nullable=False),
        sa.Column('year_month', sa.String(length=7), nullable=False),  # Format: "2024-12"
        sa.Column('usage_count', sa.Integer(), nullable=False, default=0),
        sa.Column('tokens_input', sa.Integer(), nullable=False, default=0),
        sa.Column('tokens_output', sa.Integer(), nullable=False, default=0),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.Column('updated_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('user_id', 'persona_type', 'year_month', name='uniq_user_persona_month')
    )
    op.create_index('idx_persona_usage_user', 'ai_persona_usage_monthly', ['user_id'], unique=False)
    op.create_index('idx_persona_usage_persona', 'ai_persona_usage_monthly', ['persona_type'], unique=False)
    op.create_index('idx_persona_usage_year_month', 'ai_persona_usage_monthly', ['year_month'], unique=False)


def downgrade() -> None:
    # Drop ai_persona_usage_monthly table
    op.drop_index('idx_persona_usage_year_month', table_name='ai_persona_usage_monthly')
    op.drop_index('idx_persona_usage_persona', table_name='ai_persona_usage_monthly')
    op.drop_index('idx_persona_usage_user', table_name='ai_persona_usage_monthly')
    op.drop_table('ai_persona_usage_monthly')
    
    # Drop ai_usage_monthly table
    op.drop_index('idx_usage_monthly_year_month', table_name='ai_usage_monthly')
    op.drop_index('idx_usage_monthly_user', table_name='ai_usage_monthly')
    op.drop_table('ai_usage_monthly')
    
    # Remove persona_type column from ai_logs
    op.drop_column('ai_logs', 'persona_type')
