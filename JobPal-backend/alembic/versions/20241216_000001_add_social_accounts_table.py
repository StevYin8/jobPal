"""Add social_accounts table for third-party login

Revision ID: 20241216_000001
Revises: 20241205_000001
Create Date: 2024-12-16

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '20241216_000001'
down_revision = '20241205_000001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Create social_accounts table
    op.create_table(
        'social_accounts',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.BigInteger(), nullable=False),
        sa.Column('provider', sa.String(32), nullable=False),
        sa.Column('provider_user_id', sa.String(128), nullable=False),
        sa.Column('provider_union_id', sa.String(128), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.text('CURRENT_TIMESTAMP')),
        sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.text('CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP')),
        sa.PrimaryKeyConstraint('id'),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
        sa.UniqueConstraint('provider', 'provider_user_id', name='uq_social_provider_user')
    )
    
    # Create indexes
    op.create_index('idx_social_user_id', 'social_accounts', ['user_id'])
    op.create_index('idx_social_provider', 'social_accounts', ['provider'])
    op.create_index('idx_social_provider_user_id', 'social_accounts', ['provider', 'provider_user_id'])


def downgrade() -> None:
    op.drop_index('idx_social_provider_user_id', table_name='social_accounts')
    op.drop_index('idx_social_provider', table_name='social_accounts')
    op.drop_index('idx_social_user_id', table_name='social_accounts')
    op.drop_table('social_accounts')
