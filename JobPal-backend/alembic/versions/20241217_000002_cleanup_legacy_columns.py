"""Cleanup legacy columns: remove anonymous_id and platform, keep provider_user_id and device_platform

Revision ID: 20241217_000002
Revises: 20241217_000001
Create Date: 2024-12-17

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20241217_000002'
down_revision = '20241217_000001'
branch_labels = None
depends_on = None


def upgrade():
    # First, ensure all data is migrated from legacy columns
    # Copy anonymous_id to provider_user_id where provider_user_id is empty
    op.execute("""
        UPDATE users 
        SET provider_user_id = anonymous_id 
        WHERE provider_user_id IS NULL AND anonymous_id IS NOT NULL
    """)
    
    # Copy platform to device_platform where device_platform is empty
    op.execute("""
        UPDATE users 
        SET device_platform = platform 
        WHERE device_platform IS NULL AND platform IS NOT NULL
    """)
    
    # Drop the legacy index on anonymous_id if exists
    try:
        op.drop_index('idx_users_anonymous_id', table_name='users')
    except Exception:
        pass
    
    # Drop the unique constraint on anonymous_id if exists
    try:
        op.drop_constraint('users_anonymous_id_key', 'users', type_='unique')
    except Exception:
        pass
    
    # Drop legacy columns
    op.drop_column('users', 'anonymous_id')
    op.drop_column('users', 'platform')


def downgrade():
    # Re-add legacy columns
    op.add_column('users', sa.Column('anonymous_id', sa.String(64), nullable=True))
    op.add_column('users', sa.Column('platform', sa.String(32), nullable=True))
    
    # Copy data back
    op.execute("""
        UPDATE users 
        SET anonymous_id = provider_user_id 
        WHERE provider = 'anonymous'
    """)
    op.execute("""
        UPDATE users 
        SET platform = device_platform
    """)
    
    # Re-create index
    op.create_index('idx_users_anonymous_id', 'users', ['anonymous_id'], unique=False)
