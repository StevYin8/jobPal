-- 添加官方投递链接字段
-- 运行: mysql -u root -p jobpal < migrations/add_application_url.sql

USE jobpal;

-- 添加 application_url 字段
ALTER TABLE jobs 
ADD COLUMN application_url VARCHAR(1024) NULL COMMENT '官方投递链接' 
AFTER company_address;

-- 验证字段已添加
DESCRIBE jobs;

SELECT 'Migration completed: application_url field added' AS status;
