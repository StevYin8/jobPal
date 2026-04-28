"""Add AI model pricing table

Revision ID: 0003
Revises: 0002
Create Date: 2024-12-05

Changes:
- Create ai_model_pricing table for storing model pricing configuration
- Insert initial pricing data for qwen3.6-max-preview and qwen3.6-plus
"""
from typing import Sequence, Union
from datetime import datetime

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '0003'
down_revision: Union[str, None] = '0002'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Create ai_model_pricing table
    op.create_table(
        'ai_model_pricing',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('model_code', sa.String(length=64), nullable=False),
        sa.Column('model_name', sa.String(length=128), nullable=True),
        sa.Column('provider', sa.String(length=32), nullable=False, server_default='dashscope'),
        sa.Column('input_price', sa.Numeric(precision=10, scale=4), nullable=False),
        sa.Column('output_price', sa.Numeric(precision=10, scale=4), nullable=False),
        sa.Column('input_cache_hit_price', sa.Numeric(precision=10, scale=4), nullable=True),
        sa.Column('input_batch_price', sa.Numeric(precision=10, scale=4), nullable=True),
        sa.Column('output_batch_price', sa.Numeric(precision=10, scale=4), nullable=True),
        sa.Column('max_input_tokens', sa.Integer(), nullable=True),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default='true'),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.Column('updated_at', sa.DateTime(), nullable=False),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('model_code')
    )
    op.create_index('idx_model_pricing_code', 'ai_model_pricing', ['model_code'], unique=False)
    op.create_index('idx_model_pricing_provider', 'ai_model_pricing', ['provider'], unique=False)
    
    # Insert initial pricing data
    now = datetime.utcnow()
    op.execute(
        f"""
        INSERT INTO ai_model_pricing 
        (model_code, model_name, provider, input_price, output_price, input_cache_hit_price, max_input_tokens, is_active, notes, created_at, updated_at)
        VALUES 
        ('qwen3.6-max-preview', '通义千问3.6-Max-Preview', 'dashscope', 3.2, 12.8, 0.64, 32000, true, '输入<=32k价格', '{now}', '{now}'),
        ('qwen3.6-plus', '通义千问3.6-Plus', 'dashscope', 0.15, 1.5, 0.03, 128000, true, '输入<=128k价格', '{now}', '{now}')
        """
    )


def downgrade() -> None:
    op.drop_index('idx_model_pricing_provider', table_name='ai_model_pricing')
    op.drop_index('idx_model_pricing_code', table_name='ai_model_pricing')
    op.drop_table('ai_model_pricing')
