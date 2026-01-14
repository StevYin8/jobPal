-- 添加 JD 结构化字段到 jobs 表
-- 执行时间：2025-01-14

-- 1. 添加 JD 结构化字段
ALTER TABLE jobs ADD COLUMN IF NOT EXISTS company_intro TEXT COMMENT '公司简介';
ALTER TABLE jobs ADD COLUMN IF NOT EXISTS job_requirements TEXT COMMENT '求职/申请要求';
ALTER TABLE jobs ADD COLUMN IF NOT EXISTS job_responsibilities TEXT COMMENT '岗位工作内容/职责';

-- 2. 更新 description 字段的注释
ALTER TABLE jobs MODIFY COLUMN description TEXT COMMENT '职位描述(原始JD全文)';

-- 验证字段是否添加成功
SELECT 
    COLUMN_NAME,
    COLUMN_TYPE,
    IS_NULLABLE,
    COLUMN_COMMENT
FROM 
    INFORMATION_SCHEMA.COLUMNS
WHERE 
    TABLE_NAME = 'jobs'
    AND COLUMN_NAME IN ('company_intro', 'job_requirements', 'job_responsibilities', 'description')
ORDER BY 
    ORDINAL_POSITION;
