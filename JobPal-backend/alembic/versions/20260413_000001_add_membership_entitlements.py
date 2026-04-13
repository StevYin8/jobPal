"""Add membership entitlement ledger.

Revision ID: 20260413_000001
Revises: 20260411_000001
Create Date: 2026-04-13

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = '20260413_000001'
down_revision = '20260411_000001'
branch_labels = None
depends_on = None


def _has_index(inspector, table_name: str, index_name: str) -> bool:
    return any(index.get('name') == index_name for index in inspector.get_indexes(table_name))


def _has_column(inspector, table_name: str, column_name: str) -> bool:
    return any(column.get('name') == column_name for column in inspector.get_columns(table_name))


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if not inspector.has_table('membership_entitlements'):
        op.create_table(
            'membership_entitlements',
            sa.Column('id', sa.BigInteger(), autoincrement=True, nullable=False),
            sa.Column('user_id', sa.BigInteger(), nullable=False),
            sa.Column('source', sa.String(length=32), nullable=False),
            sa.Column('kind', sa.String(length=32), nullable=False),
            sa.Column('product_id', sa.String(length=32), nullable=True),
            sa.Column('status', sa.String(length=32), nullable=False, server_default='active'),
            sa.Column('start_at', sa.DateTime(), nullable=True),
            sa.Column('end_at', sa.DateTime(), nullable=True),
            sa.Column('duration_days', sa.Integer(), nullable=True),
            sa.Column('source_ref_type', sa.String(length=64), nullable=True),
            sa.Column('source_ref_id', sa.String(length=128), nullable=True),
            sa.Column('external_transaction_id', sa.String(length=128), nullable=True),
            sa.Column('original_transaction_id', sa.String(length=128), nullable=True),
            sa.Column('meta_json', sa.Text(), nullable=True),
            sa.Column('created_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
            sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.func.now()),
            sa.PrimaryKeyConstraint('id'),
        )

    inspector = sa.inspect(bind)
    for index_name, columns in [
        ('ix_membership_entitlements_user_id', ['user_id']),
        ('ix_membership_entitlements_source', ['source']),
        ('ix_membership_entitlements_kind', ['kind']),
        ('ix_membership_entitlements_status', ['status']),
        ('ix_membership_entitlements_start_at', ['start_at']),
        ('ix_membership_entitlements_end_at', ['end_at']),
        ('ix_membership_entitlements_source_ref_id', ['source_ref_id']),
        ('ix_membership_entitlements_external_transaction_id', ['external_transaction_id']),
        ('ix_membership_entitlements_original_transaction_id', ['original_transaction_id']),
        ('idx_membership_entitlements_user_status', ['user_id', 'status']),
        ('idx_membership_entitlements_source_tx', ['source', 'external_transaction_id']),
        ('idx_membership_entitlements_user_kind', ['user_id', 'kind']),
    ]:
        if inspector.has_table('membership_entitlements') and not _has_index(inspector, 'membership_entitlements', index_name):
            op.create_index(index_name, 'membership_entitlements', columns, unique=False)

    inspector = sa.inspect(bind)
    if inspector.has_table('payment_orders') and not _has_column(inspector, 'payment_orders', 'updated_at'):
        op.add_column('payment_orders', sa.Column('updated_at', sa.DateTime(), nullable=False, server_default=sa.func.now()))


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if inspector.has_table('payment_orders') and _has_column(inspector, 'payment_orders', 'updated_at'):
        op.drop_column('payment_orders', 'updated_at')

    inspector = sa.inspect(bind)
    if inspector.has_table('membership_entitlements'):
        for index_name in [
            'idx_membership_entitlements_user_kind',
            'idx_membership_entitlements_source_tx',
            'idx_membership_entitlements_user_status',
            'ix_membership_entitlements_original_transaction_id',
            'ix_membership_entitlements_external_transaction_id',
            'ix_membership_entitlements_source_ref_id',
            'ix_membership_entitlements_end_at',
            'ix_membership_entitlements_start_at',
            'ix_membership_entitlements_status',
            'ix_membership_entitlements_kind',
            'ix_membership_entitlements_source',
            'ix_membership_entitlements_user_id',
        ]:
            if _has_index(inspector, 'membership_entitlements', index_name):
                op.drop_index(index_name, table_name='membership_entitlements')
        op.drop_table('membership_entitlements')
