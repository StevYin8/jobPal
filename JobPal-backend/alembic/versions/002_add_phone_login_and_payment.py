"""Add phone login and payment tables

Revision ID: 002_phone_payment
Revises: 
Create Date: 2024-12-12

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '0004'
down_revision = '0003'
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Add phone login fields to users table
    op.add_column('users', sa.Column('phone', sa.String(20), nullable=True, unique=True))
    op.add_column('users', sa.Column('phone_verified', sa.Boolean(), default=False))
    op.add_column('users', sa.Column('nickname', sa.String(64), nullable=True))
    op.add_column('users', sa.Column('avatar_url', sa.String(512), nullable=True))
    
    # Create index on phone
    op.create_index('idx_users_phone', 'users', ['phone'])
    
    # Create sms_codes table
    op.create_table(
        'sms_codes',
        sa.Column('id', sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column('phone', sa.String(20), nullable=False, index=True),
        sa.Column('code', sa.String(6), nullable=False),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('expires_at', sa.DateTime(), nullable=False),
        sa.Column('used', sa.Boolean(), default=False),
        sa.Column('ip_address', sa.String(64), nullable=True),
    )
    op.create_index('idx_sms_codes_phone_created', 'sms_codes', ['phone', 'created_at'])
    
    # Create sync_data table
    op.create_table(
        'sync_data',
        sa.Column('id', sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column('user_id', sa.BigInteger(), nullable=False, index=True),
        sa.Column('data_json', sa.Text(), nullable=False),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.func.now(), onupdate=sa.func.now()),
    )
    
    # Create payment_orders table
    op.create_table(
        'payment_orders',
        sa.Column('id', sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column('order_no', sa.String(64), unique=True, nullable=False, index=True),
        sa.Column('user_id', sa.BigInteger(), nullable=False, index=True),
        sa.Column('product_id', sa.String(64), nullable=False),
        sa.Column('product_name', sa.String(128), nullable=False),
        sa.Column('amount', sa.Numeric(10, 2), nullable=False),
        sa.Column('currency', sa.String(8), default='CNY'),
        sa.Column('payment_method', sa.String(32), nullable=False),
        sa.Column('status', sa.String(32), default='pending'),
        sa.Column('transaction_id', sa.String(128), nullable=True),
        sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
        sa.Column('paid_at', sa.DateTime(), nullable=True),
        sa.Column('expire_at', sa.DateTime(), nullable=False),
    )


def downgrade() -> None:
    # Drop payment_orders table
    op.drop_table('payment_orders')
    
    # Drop sync_data table
    op.drop_table('sync_data')
    
    # Drop sms_codes table
    op.drop_index('idx_sms_codes_phone_created', 'sms_codes')
    op.drop_table('sms_codes')
    
    # Remove phone login fields from users table
    op.drop_index('idx_users_phone', 'users')
    op.drop_column('users', 'avatar_url')
    op.drop_column('users', 'nickname')
    op.drop_column('users', 'phone_verified')
    op.drop_column('users', 'phone')
