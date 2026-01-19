-- 添加 company_address 字段到 jobs 表
-- 2026-01-17

ALTER TABLE jobs 
ADD COLUMN company_address VARCHAR(500) NULL COMMENT '公司地址' 
AFTER contact_wechat;
