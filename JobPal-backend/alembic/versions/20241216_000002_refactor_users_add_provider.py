"""Refactor users table: add provider fields for multi-platform login

Revision ID: 20241216_000002
Revises: 20241216_000001
Create Date: 2024-12-16

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '20241216_000002'
down_revision = '20241216_000001'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Add new columns
    op.add_column('users', sa.Column('provider', sa.String(32), nullable=True))
    op.add_column('users', sa.Column('provider_user_id', sa.String(128), nullable=True))
    op.add_column('users', sa.Column('provider_union_id', sa.String(128), nullable=True))
    op.add_column('users', sa.Column('device_platform', sa.String(32), nullable=True))
    
    # Migrate existing data: copy anonymous_id to provider_user_id, set provider to 'anonymous'
    op.execute("UPDATE users SET provider = 'anonymous', provider_user_id = anonymous_id WHERE provider IS NULL")
    
    # Copy platform to device_platform
    op.execute("UPDATE users SET device_platform = platform WHERE device_platform IS NULL AND platform IS NOT NULL")
    
    # Make provider and provider_user_id NOT NULL
    op.alter_column(
        'users',
        'provider',
        existing_type=sa.String(32),
        existing_nullable=True,
        nullable=False,
        server_default='anonymous',
    )
    op.alter_column(
        'users',
        'provider_user_id',
        existing_type=sa.String(128),
        existing_nullable=True,
        nullable=False,
    )
    
    # Create unique constraint and index
    op.create_unique_constraint('uq_provider_user', 'users', ['provider', 'provider_user_id'])
    op.create_index('idx_users_provider_user', 'users', ['provider', 'provider_user_id'])
    
    # Drop social_accounts table (no longer needed)
    op.drop_table('social_accounts')


def downgrade() -> None:
    # Recreate social_accounts table
    op.create_table(
        'social_accounts',
        sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
        sa.Column('user_id', sa.BigInteger(), nullable=False),
        sa.Column('provider', sa.String(32), nullable=False),
        sa.Column('provider_user_id', sa.String(128), nullable=False),
        sa.Column('provider_union_id', sa.String(128), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False),
        sa.Column('updated_at', sa.DateTime(), nullable=False),
        sa.PrimaryKeyConstraint('id'),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
        sa.UniqueConstraint('provider', 'provider_user_id', name='uq_social_provider_user')
    )
    
    # Drop new columns and constraints
    op.drop_index('idx_users_provider_user', table_name='users')
    op.drop_constraint('uq_provider_user', 'users', type_='unique')
    op.drop_column('users', 'device_platform')
    op.drop_column('users', 'provider_union_id')
    op.drop_column('users', 'provider_user_id')
    op.drop_column('users', 'provider')
