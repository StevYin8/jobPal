"""Add redeem code membership tables.

Revision ID: 20260411_000001
Revises: 20260318_000001
Create Date: 2026-04-11

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20260411_000001'
down_revision = '20260318_000001'
branch_labels = None
depends_on = None


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return any(index.get('name') == index_name for index in inspector.get_indexes(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table('redeem_codes'):
        op.create_table(
            'redeem_codes',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('code_text', sa.String(length=64), nullable=False),
            sa.Column('reward_type', sa.String(length=32), nullable=False),
            sa.Column('status', sa.String(length=32), nullable=False, server_default='unused'),
            sa.Column('batch_no', sa.String(length=64), nullable=True),
            sa.Column('channel', sa.String(length=64), nullable=True),
            sa.Column('assigned_user_id', sa.BigInteger(), nullable=True),
            sa.Column('redeemed_by_user_id', sa.BigInteger(), nullable=True),
            sa.Column('redeemed_at', sa.DateTime(), nullable=True),
            sa.Column('expires_at', sa.DateTime(), nullable=True),
            sa.Column('remark', sa.Text(), nullable=True),
            sa.Column('meta_json', sa.Text(), nullable=True),
            sa.Column('created_by', sa.String(length=64), nullable=True),
            sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
            sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
            sa.PrimaryKeyConstraint('id'),
            sa.UniqueConstraint('code_text', name='uq_redeem_codes_code_text'),
        )

    inspector = sa.inspect(bind)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'ix_redeem_codes_code_text'):
        op.create_index('ix_redeem_codes_code_text', 'redeem_codes', ['code_text'], unique=False)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'ix_redeem_codes_status'):
        op.create_index('ix_redeem_codes_status', 'redeem_codes', ['status'], unique=False)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'ix_redeem_codes_batch_no'):
        op.create_index('ix_redeem_codes_batch_no', 'redeem_codes', ['batch_no'], unique=False)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'ix_redeem_codes_assigned_user_id'):
        op.create_index('ix_redeem_codes_assigned_user_id', 'redeem_codes', ['assigned_user_id'], unique=False)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'ix_redeem_codes_redeemed_by_user_id'):
        op.create_index('ix_redeem_codes_redeemed_by_user_id', 'redeem_codes', ['redeemed_by_user_id'], unique=False)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'ix_redeem_codes_expires_at'):
        op.create_index('ix_redeem_codes_expires_at', 'redeem_codes', ['expires_at'], unique=False)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'idx_redeem_codes_batch_status'):
        op.create_index('idx_redeem_codes_batch_status', 'redeem_codes', ['batch_no', 'status'], unique=False)
    if inspector.has_table('redeem_codes') and not _has_index(inspector, 'redeem_codes', 'idx_redeem_codes_status_expires_at'):
        op.create_index('idx_redeem_codes_status_expires_at', 'redeem_codes', ['status', 'expires_at'], unique=False)

    if not inspector.has_table('redeem_code_redemptions'):
        op.create_table(
            'redeem_code_redemptions',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('redeem_code_id', sa.BigInteger(), nullable=True),
            sa.Column('user_id', sa.BigInteger(), nullable=False),
            sa.Column('input_code_text', sa.String(length=64), nullable=False),
            sa.Column('reward_type', sa.String(length=32), nullable=True),
            sa.Column('membership_before_type', sa.String(length=32), nullable=True),
            sa.Column('membership_before_expire_at', sa.DateTime(), nullable=True),
            sa.Column('membership_after_type', sa.String(length=32), nullable=True),
            sa.Column('membership_after_expire_at', sa.DateTime(), nullable=True),
            sa.Column('device_id', sa.String(length=128), nullable=True),
            sa.Column('ip_address', sa.String(length=64), nullable=True),
            sa.Column('platform', sa.String(length=32), nullable=True),
            sa.Column('idempotency_key', sa.String(length=128), nullable=True),
            sa.Column('result_status', sa.String(length=32), nullable=False),
            sa.Column('failure_reason', sa.String(length=255), nullable=True),
            sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
            sa.PrimaryKeyConstraint('id'),
        )

    inspector = sa.inspect(bind)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'ix_redeem_code_redemptions_redeem_code_id'):
        op.create_index('ix_redeem_code_redemptions_redeem_code_id', 'redeem_code_redemptions', ['redeem_code_id'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'ix_redeem_code_redemptions_user_id'):
        op.create_index('ix_redeem_code_redemptions_user_id', 'redeem_code_redemptions', ['user_id'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'ix_redeem_code_redemptions_input_code_text'):
        op.create_index('ix_redeem_code_redemptions_input_code_text', 'redeem_code_redemptions', ['input_code_text'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'ix_redeem_code_redemptions_device_id'):
        op.create_index('ix_redeem_code_redemptions_device_id', 'redeem_code_redemptions', ['device_id'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'ix_redeem_code_redemptions_ip_address'):
        op.create_index('ix_redeem_code_redemptions_ip_address', 'redeem_code_redemptions', ['ip_address'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'ix_redeem_code_redemptions_idempotency_key'):
        op.create_index('ix_redeem_code_redemptions_idempotency_key', 'redeem_code_redemptions', ['idempotency_key'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'ix_redeem_code_redemptions_result_status'):
        op.create_index('ix_redeem_code_redemptions_result_status', 'redeem_code_redemptions', ['result_status'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'idx_redeem_redemptions_user_code'):
        op.create_index('idx_redeem_redemptions_user_code', 'redeem_code_redemptions', ['user_id', 'input_code_text'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'idx_redeem_redemptions_idempotency'):
        op.create_index('idx_redeem_redemptions_idempotency', 'redeem_code_redemptions', ['user_id', 'input_code_text', 'idempotency_key'], unique=False)
    if inspector.has_table('redeem_code_redemptions') and not _has_index(inspector, 'redeem_code_redemptions', 'idx_redeem_redemptions_user_created_at'):
        op.create_index('idx_redeem_redemptions_user_created_at', 'redeem_code_redemptions', ['user_id', 'created_at'], unique=False)


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table('redeem_code_redemptions'):
        for index_name in [
            'idx_redeem_redemptions_user_created_at',
            'idx_redeem_redemptions_idempotency',
            'idx_redeem_redemptions_user_code',
            'ix_redeem_code_redemptions_result_status',
            'ix_redeem_code_redemptions_idempotency_key',
            'ix_redeem_code_redemptions_ip_address',
            'ix_redeem_code_redemptions_device_id',
            'ix_redeem_code_redemptions_input_code_text',
            'ix_redeem_code_redemptions_user_id',
            'ix_redeem_code_redemptions_redeem_code_id',
        ]:
            if _has_index(inspector, 'redeem_code_redemptions', index_name):
                op.drop_index(index_name, table_name='redeem_code_redemptions')
        op.drop_table('redeem_code_redemptions')

    inspector = sa.inspect(bind)
    if inspector.has_table('redeem_codes'):
        for index_name in [
            'idx_redeem_codes_status_expires_at',
            'idx_redeem_codes_batch_status',
            'ix_redeem_codes_expires_at',
            'ix_redeem_codes_redeemed_by_user_id',
            'ix_redeem_codes_assigned_user_id',
            'ix_redeem_codes_batch_no',
            'ix_redeem_codes_status',
            'ix_redeem_codes_code_text',
        ]:
            if _has_index(inspector, 'redeem_codes', index_name):
                op.drop_index(index_name, table_name='redeem_codes')
        op.drop_table('redeem_codes')
