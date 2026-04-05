"""Add jobs and job_scrape_logs tables for job aggregation system.

Revision ID: 20260113_000001
Revises: 20260103_000001_add_password_hash
Create Date: 2026-01-13

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20260113_000001'
down_revision = '20260103_000001'
branch_labels = None
depends_on = None


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return any(index.get('name') == index_name for index in inspector.get_indexes(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    # === 创建 jobs 表（兼容线上已存在场景）===
    if not inspector.has_table('jobs'):
        op.create_table(
            'jobs',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('title', sa.String(255), nullable=False, comment='职位名称'),
            sa.Column('company', sa.String(255), nullable=False, comment='公司名称'),
            sa.Column('city', sa.String(100), nullable=True, comment='工作城市'),
            sa.Column('district', sa.String(100), nullable=True, comment='工作区域'),
            sa.Column('salary_min', sa.Integer(), nullable=True, comment='最低月薪(元)'),
            sa.Column('salary_max', sa.Integer(), nullable=True, comment='最高月薪(元)'),
            sa.Column('salary_months', sa.Integer(), nullable=True, default=12, comment='年薪月数'),
            sa.Column('salary_raw', sa.String(100), nullable=True, comment='原始薪资文本'),
            sa.Column('description', sa.Text(), nullable=True, comment='职位描述'),
            sa.Column('requirements', sa.Text(), nullable=True, comment='任职要求'),
            sa.Column('benefits', sa.Text(), nullable=True, comment='福利待遇'),
            sa.Column('company_size', sa.String(50), nullable=True, comment='公司规模'),
            sa.Column('company_industry', sa.String(100), nullable=True, comment='公司行业'),
            sa.Column('company_stage', sa.String(50), nullable=True, comment='融资阶段'),
            sa.Column('experience_required', sa.String(50), nullable=True, comment='经验要求'),
            sa.Column('education_required', sa.String(50), nullable=True, comment='学历要求'),
            sa.Column('job_type', sa.String(50), nullable=True, default='full-time', comment='工作类型'),
            sa.Column('is_remote', sa.Boolean(), default=False, comment='是否远程'),
            sa.Column('tags', sa.JSON(), nullable=True, comment='职位标签'),
            sa.Column('skills', sa.JSON(), nullable=True, comment='技能要求'),
            sa.Column('source', sa.String(50), nullable=False, comment='数据来源'),
            sa.Column('source_id', sa.String(255), nullable=True, comment='源平台职位ID'),
            sa.Column('url', sa.String(1024), nullable=False, comment='原文链接'),
            sa.Column('url_hash', sa.String(64), nullable=False, comment='URL哈希(去重)'),
            sa.Column('publisher_name', sa.String(100), nullable=True, comment='发布者姓名'),
            sa.Column('publisher_title', sa.String(100), nullable=True, comment='发布者职位'),
            sa.Column('pub_date', sa.DateTime(), nullable=True, comment='发布时间'),
            sa.Column('is_active', sa.Boolean(), default=True, comment='是否有效'),
            sa.Column('view_count', sa.Integer(), default=0, comment='浏览次数'),
            sa.Column('apply_count', sa.Integer(), default=0, comment='申请次数'),
            sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.func.now(), comment='入库时间'),
            sa.Column('updated_at', sa.DateTime(timezone=True), nullable=True, comment='更新时间'),
            sa.Column('last_scraped_at', sa.DateTime(timezone=True), nullable=True, comment='最后爬取时间'),
            sa.PrimaryKeyConstraint('id'),
            sa.UniqueConstraint('url_hash', name='uq_jobs_url_hash'),
        )

    inspector = sa.inspect(bind)
    if not _has_index(inspector, 'jobs', 'idx_jobs_source'):
        op.create_index('idx_jobs_source', 'jobs', ['source'])
    if not _has_index(inspector, 'jobs', 'idx_jobs_city_source'):
        op.create_index('idx_jobs_city_source', 'jobs', ['city', 'source'])
    if not _has_index(inspector, 'jobs', 'idx_jobs_pub_date'):
        op.create_index('idx_jobs_pub_date', 'jobs', ['pub_date'])
    if not _has_index(inspector, 'jobs', 'idx_jobs_salary'):
        op.create_index('idx_jobs_salary', 'jobs', ['salary_min', 'salary_max'])
    if not _has_index(inspector, 'jobs', 'idx_jobs_remote'):
        op.create_index('idx_jobs_remote', 'jobs', ['is_remote'])
    if not _has_index(inspector, 'jobs', 'idx_jobs_active'):
        op.create_index('idx_jobs_active', 'jobs', ['is_active'])

    # === 创建 job_scrape_logs 表（兼容线上已存在场景）===
    if not inspector.has_table('job_scrape_logs'):
        op.create_table(
            'job_scrape_logs',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('source', sa.String(50), nullable=False, comment='数据来源'),
            sa.Column('keyword', sa.String(100), nullable=True, comment='搜索关键词'),
            sa.Column('city', sa.String(100), nullable=True, comment='搜索城市'),
            sa.Column('total_found', sa.Integer(), default=0, comment='发现职位数'),
            sa.Column('new_added', sa.Integer(), default=0, comment='新增职位数'),
            sa.Column('updated', sa.Integer(), default=0, comment='更新职位数'),
            sa.Column('failed', sa.Integer(), default=0, comment='失败数'),
            sa.Column('status', sa.String(20), default='running', comment='状态'),
            sa.Column('error_message', sa.Text(), nullable=True, comment='错误信息'),
            sa.Column('started_at', sa.DateTime(timezone=True), server_default=sa.func.now()),
            sa.Column('finished_at', sa.DateTime(timezone=True), nullable=True),
            sa.Column('duration_seconds', sa.Integer(), nullable=True, comment='耗时(秒)'),
            sa.PrimaryKeyConstraint('id'),
        )

    inspector = sa.inspect(bind)
    if not _has_index(inspector, 'job_scrape_logs', 'idx_scrape_logs_source'):
        op.create_index('idx_scrape_logs_source', 'job_scrape_logs', ['source'])
    if not _has_index(inspector, 'job_scrape_logs', 'idx_scrape_logs_started'):
        op.create_index('idx_scrape_logs_started', 'job_scrape_logs', ['started_at'])


def downgrade() -> None:
    inspector = sa.inspect(op.get_bind())

    if inspector.has_table('job_scrape_logs'):
        if _has_index(inspector, 'job_scrape_logs', 'idx_scrape_logs_started'):
            op.drop_index('idx_scrape_logs_started', table_name='job_scrape_logs')
        if _has_index(inspector, 'job_scrape_logs', 'idx_scrape_logs_source'):
            op.drop_index('idx_scrape_logs_source', table_name='job_scrape_logs')
        op.drop_table('job_scrape_logs')

    inspector = sa.inspect(op.get_bind())
    if inspector.has_table('jobs'):
        if _has_index(inspector, 'jobs', 'idx_jobs_active'):
            op.drop_index('idx_jobs_active', table_name='jobs')
        if _has_index(inspector, 'jobs', 'idx_jobs_remote'):
            op.drop_index('idx_jobs_remote', table_name='jobs')
        if _has_index(inspector, 'jobs', 'idx_jobs_salary'):
            op.drop_index('idx_jobs_salary', table_name='jobs')
        if _has_index(inspector, 'jobs', 'idx_jobs_pub_date'):
            op.drop_index('idx_jobs_pub_date', table_name='jobs')
        if _has_index(inspector, 'jobs', 'idx_jobs_city_source'):
            op.drop_index('idx_jobs_city_source', table_name='jobs')
        if _has_index(inspector, 'jobs', 'idx_jobs_source'):
            op.drop_index('idx_jobs_source', table_name='jobs')
        op.drop_table('jobs')
