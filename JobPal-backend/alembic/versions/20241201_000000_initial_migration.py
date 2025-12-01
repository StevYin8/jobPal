"""Initial migration - create users, ai_usage_daily, ai_logs tables

Revision ID: 0001
Revises: 
Create Date: 2024-12-01

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '0001'
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Create users table
    op.create_table(
        'users',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('anonymous_id', sa.String(length=64), nullable=False),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.Column('updated_at', sa.DateTime(), nullable=False),
        sa.Column('last_ip', sa.String(length=64), nullable=True),
        sa.Column('last_seen_at', sa.DateTime(), nullable=True),
        sa.Column('platform', sa.String(length=32), nullable=True),
        sa.Column('app_version', sa.String(length=32), nullable=True),
        sa.Column('is_pro', sa.Boolean(), nullable=True, default=False),
        sa.Column('pro_type', sa.String(length=32), nullable=True),
        sa.Column('pro_expire_at', sa.DateTime(), nullable=True),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('anonymous_id')
    )
    op.create_index('idx_users_anonymous_id', 'users', ['anonymous_id'], unique=False)
    
    # Create ai_usage_daily table
    op.create_table(
        'ai_usage_daily',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.BigInteger(), nullable=False),
        sa.Column('date', sa.Date(), nullable=False),
        sa.Column('calls_used', sa.Integer(), nullable=False, default=0),
        sa.Column('tokens_input', sa.Integer(), nullable=False, default=0),
        sa.Column('tokens_output', sa.Integer(), nullable=False, default=0),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.Column('updated_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('user_id', 'date', name='uniq_user_date')
    )
    op.create_index('idx_ai_usage_user_date', 'ai_usage_daily', ['user_id', 'date'], unique=False)
    
    # Create ai_logs table
    op.create_table(
        'ai_logs',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.BigInteger(), nullable=False),
        sa.Column('task_type', sa.String(length=64), nullable=False),
        sa.Column('model_name', sa.String(length=64), nullable=False),
        sa.Column('prompt_tokens', sa.Integer(), nullable=False, default=0),
        sa.Column('completion_tokens', sa.Integer(), nullable=False, default=0),
        sa.Column('total_tokens', sa.Integer(), nullable=False, default=0),
        sa.Column('status', sa.String(length=32), nullable=False),
        sa.Column('error_code', sa.String(length=64), nullable=True),
        sa.Column('error_message', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id')
    )
    op.create_index('idx_ai_logs_user_id', 'ai_logs', ['user_id'], unique=False)
    op.create_index('idx_ai_logs_created_at', 'ai_logs', ['created_at'], unique=False)
    op.create_index('idx_ai_logs_task_type', 'ai_logs', ['task_type'], unique=False)


def downgrade() -> None:
    op.drop_index('idx_ai_logs_task_type', table_name='ai_logs')
    op.drop_index('idx_ai_logs_created_at', table_name='ai_logs')
    op.drop_index('idx_ai_logs_user_id', table_name='ai_logs')
    op.drop_table('ai_logs')
    
    op.drop_index('idx_ai_usage_user_date', table_name='ai_usage_daily')
    op.drop_table('ai_usage_daily')
    
    op.drop_index('idx_users_anonymous_id', table_name='users')
    op.drop_table('users')
