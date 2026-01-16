-- Migration: Add contact fields and change city to JSON array
-- Date: 2026-01-16
-- Description: 
--   1. Add contact_email, contact_phone, contact_wechat columns
--   2. Change city from VARCHAR to JSON to support multiple cities

-- Step 1: Add contact fields
ALTER TABLE jobs 
ADD COLUMN contact_email VARCHAR(255) NULL COMMENT '联系邮箱' AFTER pub_date,
ADD COLUMN contact_phone VARCHAR(50) NULL COMMENT '联系电话' AFTER contact_email,
ADD COLUMN contact_wechat VARCHAR(100) NULL COMMENT '微信号' AFTER contact_phone;

-- Step 2: Create a temporary column for city migration
ALTER TABLE jobs 
ADD COLUMN city_new JSON NULL COMMENT '工作城市(JSON数组，最多5个)' AFTER company;

-- Step 3: Migrate existing city data to JSON array
-- Convert single city string to JSON array: "北京" -> ["北京"]
UPDATE jobs 
SET city_new = JSON_ARRAY(city) 
WHERE city IS NOT NULL AND city != '';

-- Step 4: Drop old city column and rename new one
ALTER TABLE jobs DROP COLUMN city;
ALTER TABLE jobs CHANGE COLUMN city_new city JSON NULL COMMENT '工作城市(JSON数组，最多5个)';

-- Step 5: Add index for contact fields (optional, for search optimization)
CREATE INDEX idx_jobs_contact_email ON jobs(contact_email);

-- Verification queries (run these to check migration success):
-- SELECT id, title, city, contact_email, contact_phone, contact_wechat FROM jobs LIMIT 10;
-- SELECT COUNT(*) as total, COUNT(city) as with_city, COUNT(contact_email) as with_email FROM jobs;
