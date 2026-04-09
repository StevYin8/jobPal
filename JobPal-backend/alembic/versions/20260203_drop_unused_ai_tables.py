"""Drop unused AI tables: ai_usage_daily, ai_persona_usage_monthly, ai_model_pricing

Revision ID: drop_unused_ai_tables
Revises: 
Create Date: 2026-02-03

精简 AI 相关数据库，只保留：
- ai_logs: 详细调用日志
- ai_usage_monthly: 月度统计（限流）
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'drop_unused_ai_tables'
down_revision: Union[str, None] = None  # 需要根据实际情况设置
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _has_table(inspector, table_name: str) -> bool:
    return inspector.has_table(table_name)


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return any(index.get('name') == index_name for index in inspector.get_indexes(table_name))


def upgrade() -> None:
    """Drop unused tables."""
    inspector = sa.inspect(op.get_bind())

    if _has_table(inspector, 'ai_usage_daily'):
        op.drop_table('ai_usage_daily')

    if _has_table(inspector, 'ai_persona_usage_monthly'):
        op.drop_table('ai_persona_usage_monthly')

    if _has_table(inspector, 'ai_model_pricing'):
        op.drop_table('ai_model_pricing')



def downgrade() -> None:
    """Recreate dropped tables (如需回滚)."""
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not _has_table(inspector, 'ai_usage_daily'):
        op.create_table(
            'ai_usage_daily',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('user_id', sa.BigInteger(), nullable=False),
            sa.Column('date', sa.Date(), nullable=False),
            sa.Column('calls_used', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('tokens_input', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('tokens_output', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('created_at', sa.DateTime(), nullable=False),
            sa.Column('updated_at', sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(['user_id'], ['users.id'], ),
            sa.PrimaryKeyConstraint('id'),
            sa.UniqueConstraint('user_id', 'date', name='uniq_user_date')
        )

    inspector = sa.inspect(bind)
    if _has_table(inspector, 'ai_usage_daily') and not _has_index(inspector, 'ai_usage_daily', 'idx_ai_usage_user_date'):
        op.create_index('idx_ai_usage_user_date', 'ai_usage_daily', ['user_id', 'date'])

    if not _has_table(inspector, 'ai_persona_usage_monthly'):
        op.create_table(
            'ai_persona_usage_monthly',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('user_id', sa.BigInteger(), nullable=False),
            sa.Column('persona_type', sa.String(32), nullable=False),
            sa.Column('year_month', sa.String(7), nullable=False),
            sa.Column('usage_count', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('tokens_input', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('tokens_output', sa.Integer(), nullable=False, server_default='0'),
            sa.Column('created_at', sa.DateTime(), nullable=False),
            sa.Column('updated_at', sa.DateTime(), nullable=False),
            sa.ForeignKeyConstraint(['user_id'], ['users.id'], ),
            sa.PrimaryKeyConstraint('id'),
            sa.UniqueConstraint('user_id', 'persona_type', 'year_month', name='uniq_user_persona_month')
        )

    inspector = sa.inspect(bind)
    if _has_table(inspector, 'ai_persona_usage_monthly') and not _has_index(inspector, 'ai_persona_usage_monthly', 'idx_persona_usage_user'):
        op.create_index('idx_persona_usage_user', 'ai_persona_usage_monthly', ['user_id'])
    if _has_table(inspector, 'ai_persona_usage_monthly') and not _has_index(inspector, 'ai_persona_usage_monthly', 'idx_persona_usage_persona'):
        op.create_index('idx_persona_usage_persona', 'ai_persona_usage_monthly', ['persona_type'])
    if _has_table(inspector, 'ai_persona_usage_monthly') and not _has_index(inspector, 'ai_persona_usage_monthly', 'idx_persona_usage_year_month'):
        op.create_index('idx_persona_usage_year_month', 'ai_persona_usage_monthly', ['year_month'])

    if not _has_table(inspector, 'ai_model_pricing'):
        op.create_table(
            'ai_model_pricing',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('model_code', sa.String(64), nullable=False),
            sa.Column('model_name', sa.String(128), nullable=True),
            sa.Column('provider', sa.String(32), nullable=False, server_default='dashscope'),
            sa.Column('input_price', sa.Numeric(10, 4), nullable=False),
            sa.Column('output_price', sa.Numeric(10, 4), nullable=False),
            sa.Column('input_cache_hit_price', sa.Numeric(10, 4), nullable=True),
            sa.Column('input_batch_price', sa.Numeric(10, 4), nullable=True),
            sa.Column('output_batch_price', sa.Numeric(10, 4), nullable=True),
            sa.Column('max_input_tokens', sa.Integer(), nullable=True),
            sa.Column('is_active', sa.Boolean(), nullable=False, server_default='1'),
            sa.Column('notes', sa.Text(), nullable=True),
            sa.Column('created_at', sa.DateTime(), nullable=False),
            sa.Column('updated_at', sa.DateTime(), nullable=False),
            sa.PrimaryKeyConstraint('id'),
            sa.UniqueConstraint('model_code')
        )

    inspector = sa.inspect(bind)
    if _has_table(inspector, 'ai_model_pricing') and not _has_index(inspector, 'ai_model_pricing', 'idx_model_pricing_code'):
        op.create_index('idx_model_pricing_code', 'ai_model_pricing', ['model_code'])
    if _has_table(inspector, 'ai_model_pricing') and not _has_index(inspector, 'ai_model_pricing', 'idx_model_pricing_provider'):
        op.create_index('idx_model_pricing_provider', 'ai_model_pricing', ['provider'])
