"""Reorder users table columns for better readability

Revision ID: 20241217_000003
Revises: 20241217_000002
Create Date: 2024-12-17

Order:
1. Primary key (id)
2. Provider/identity fields (provider, provider_user_id, provider_union_id)
3. Phone fields (phone, phone_verified)
4. Profile fields (nickname, avatar_url, email, job_intention, job_intention_detail)
5. Subscription fields (is_pro, pro_type, pro_expire_at)
6. Device/session fields (device_platform, app_version, last_ip, last_seen_at)
7. Timestamps (created_at, updated_at)
"""
from alembic import op


# revision identifiers, used by Alembic.
revision = '20241217_000003'
down_revision = '20241217_000002'
branch_labels = None
depends_on = None


def upgrade():
    # Reorder columns using MODIFY COLUMN ... AFTER ...
    # MySQL syntax: ALTER TABLE t MODIFY COLUMN col type AFTER other_col
    
    # 1. Provider fields after id
    op.execute("ALTER TABLE users MODIFY COLUMN provider varchar(32) NOT NULL DEFAULT 'anonymous' AFTER id")
    op.execute("ALTER TABLE users MODIFY COLUMN provider_user_id varchar(128) NOT NULL AFTER provider")
    op.execute("ALTER TABLE users MODIFY COLUMN provider_union_id varchar(128) NULL AFTER provider_user_id")
    
    # 2. Phone fields
    op.execute("ALTER TABLE users MODIFY COLUMN phone varchar(20) NULL AFTER provider_union_id")
    op.execute("ALTER TABLE users MODIFY COLUMN phone_verified tinyint(1) NULL DEFAULT 0 AFTER phone")
    
    # 3. Profile fields
    op.execute("ALTER TABLE users MODIFY COLUMN nickname varchar(64) NULL AFTER phone_verified")
    op.execute("ALTER TABLE users MODIFY COLUMN avatar_url varchar(512) NULL AFTER nickname")
    op.execute("ALTER TABLE users MODIFY COLUMN email varchar(128) NULL AFTER avatar_url")
    op.execute("ALTER TABLE users MODIFY COLUMN job_intention varchar(128) NULL AFTER email")
    op.execute("ALTER TABLE users MODIFY COLUMN job_intention_detail text NULL AFTER job_intention")
    
    # 4. Subscription fields
    op.execute("ALTER TABLE users MODIFY COLUMN is_pro tinyint(1) NULL AFTER job_intention_detail")
    op.execute("ALTER TABLE users MODIFY COLUMN pro_type varchar(32) NULL AFTER is_pro")
    op.execute("ALTER TABLE users MODIFY COLUMN pro_expire_at datetime NULL AFTER pro_type")
    
    # 5. Device/session fields
    op.execute("ALTER TABLE users MODIFY COLUMN device_platform varchar(32) NULL AFTER pro_expire_at")
    op.execute("ALTER TABLE users MODIFY COLUMN app_version varchar(32) NULL AFTER device_platform")
    op.execute("ALTER TABLE users MODIFY COLUMN last_ip varchar(64) NULL AFTER app_version")
    op.execute("ALTER TABLE users MODIFY COLUMN last_seen_at datetime NULL AFTER last_ip")
    
    # 6. Timestamps at the end
    op.execute("ALTER TABLE users MODIFY COLUMN created_at datetime NOT NULL AFTER last_seen_at")
    op.execute("ALTER TABLE users MODIFY COLUMN updated_at datetime NOT NULL AFTER created_at")


def downgrade():
    # Downgrade is not really needed for column reordering
    # but we can restore original order if needed
    pass
