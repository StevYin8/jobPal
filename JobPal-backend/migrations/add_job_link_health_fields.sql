-- 添加职位链接健康检查字段
-- 运行: mysql -u root -p jobpal < migrations/add_job_link_health_fields.sql

USE jobpal;

ALTER TABLE jobs
ADD COLUMN inactive_reason VARCHAR(100) NULL COMMENT '下架/失效原因' AFTER is_active,
ADD COLUMN link_check_status VARCHAR(30) NULL COMMENT '链接检查状态: unchecked, ok, invalid, error' AFTER inactive_reason,
ADD COLUMN link_check_reason VARCHAR(255) NULL COMMENT '链接检查详情' AFTER link_check_status,
ADD COLUMN link_checked_at DATETIME NULL COMMENT '最后链接检查时间' AFTER link_check_reason;

CREATE INDEX idx_jobs_link_check_status ON jobs (link_check_status);
CREATE INDEX idx_jobs_link_checked_at ON jobs (link_checked_at);

UPDATE jobs
SET link_check_status = 'unchecked'
WHERE link_check_status IS NULL;

SELECT 'Migration completed: job link health fields added' AS status;
