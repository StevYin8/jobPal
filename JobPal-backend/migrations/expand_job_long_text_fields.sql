-- Expand scraped JD text fields to avoid MySQL 1406 "Data too long" errors.
-- TEXT is limited to 65,535 bytes; LONGTEXT supports up to 4GB.

ALTER TABLE jobs MODIFY COLUMN description LONGTEXT NULL COMMENT '职位描述(原始JD全文)';
ALTER TABLE jobs MODIFY COLUMN company_intro LONGTEXT NULL COMMENT '公司简介';
ALTER TABLE jobs MODIFY COLUMN job_requirements LONGTEXT NULL COMMENT '求职/申请要求';
ALTER TABLE jobs MODIFY COLUMN job_responsibilities LONGTEXT NULL COMMENT '岗位工作内容/职责';
ALTER TABLE jobs MODIFY COLUMN search_text LONGTEXT NULL COMMENT '搜索聚合文本';

SELECT
    COLUMN_NAME,
    COLUMN_TYPE,
    CHARACTER_MAXIMUM_LENGTH,
    CHARACTER_OCTET_LENGTH,
    COLUMN_COMMENT
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME = 'jobs'
  AND COLUMN_NAME IN (
      'description',
      'company_intro',
      'job_requirements',
      'job_responsibilities',
      'search_text'
  )
ORDER BY FIELD(
    COLUMN_NAME,
    'description',
    'company_intro',
    'job_requirements',
    'job_responsibilities',
    'search_text'
);
