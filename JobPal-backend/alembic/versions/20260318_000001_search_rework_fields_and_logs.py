"""Add search structured fields and search query logs.

Revision ID: 20260318_000001
Revises: 20260224_000001
Create Date: 2026-03-18

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20260318_000001'
down_revision = '20260224_000001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # jobs: structured search fields
    op.add_column('jobs', sa.Column('title_normalized', sa.String(length=255), nullable=True, comment='标准化职位名称'))
    op.add_column('jobs', sa.Column('company_normalized', sa.String(length=255), nullable=True, comment='标准化公司名称'))
    op.add_column('jobs', sa.Column('search_text', sa.Text(), nullable=True, comment='搜索聚合文本'))
    op.add_column('jobs', sa.Column('search_quality_score', sa.Float(), nullable=False, server_default='0', comment='搜索质量分'))

    op.create_index('idx_jobs_title_normalized', 'jobs', ['title_normalized'], unique=False)
    op.create_index('idx_jobs_company_normalized', 'jobs', ['company_normalized'], unique=False)
    op.create_index('idx_jobs_search_quality_score', 'jobs', ['search_quality_score'], unique=False)

    # search_query_logs
    op.create_table(
        'search_query_logs',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('query', sa.String(length=255), nullable=False, comment='原始搜索词'),
        sa.Column('normalized_query', sa.String(length=255), nullable=True, comment='标准化搜索词'),
        sa.Column('corrected_query', sa.String(length=255), nullable=True, comment='纠错后的搜索词'),
        sa.Column('query_type', sa.String(length=50), nullable=True, comment='查询类型'),
        sa.Column('city', sa.String(length=100), nullable=True, comment='搜索城市'),
        sa.Column('result_count', sa.Integer(), nullable=True, server_default='0', comment='结果数量'),
        sa.Column('suggestion_count', sa.Integer(), nullable=True, server_default='0', comment='联想数量'),
        sa.Column('zero_result', sa.Boolean(), nullable=True, server_default=sa.text('0'), comment='是否0结果'),
        sa.Column('used_fallback', sa.Boolean(), nullable=True, server_default=sa.text('0'), comment='是否启用兜底'),
        sa.Column('sort_version', sa.String(length=50), nullable=True, server_default='discover_v2', comment='排序版本'),
        sa.Column('latency_ms', sa.Integer(), nullable=True, comment='搜索耗时毫秒'),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=True, server_default=sa.text('CURRENT_TIMESTAMP'), comment='创建时间'),
        sa.PrimaryKeyConstraint('id')
    )

    op.create_index('idx_search_query_logs_query', 'search_query_logs', ['query'], unique=False)
    op.create_index('idx_search_query_logs_normalized', 'search_query_logs', ['normalized_query'], unique=False)
    op.create_index('idx_search_query_logs_created_at', 'search_query_logs', ['created_at'], unique=False)
    op.create_index('idx_search_query_logs_query_type', 'search_query_logs', ['query_type'], unique=False)


def downgrade() -> None:
    op.drop_index('idx_search_query_logs_query_type', table_name='search_query_logs')
    op.drop_index('idx_search_query_logs_created_at', table_name='search_query_logs')
    op.drop_index('idx_search_query_logs_normalized', table_name='search_query_logs')
    op.drop_index('idx_search_query_logs_query', table_name='search_query_logs')
    op.drop_table('search_query_logs')

    op.drop_index('idx_jobs_search_quality_score', table_name='jobs')
    op.drop_index('idx_jobs_company_normalized', table_name='jobs')
    op.drop_index('idx_jobs_title_normalized', table_name='jobs')
    op.drop_column('jobs', 'search_quality_score')
    op.drop_column('jobs', 'search_text')
    op.drop_column('jobs', 'company_normalized')
    op.drop_column('jobs', 'title_normalized')
