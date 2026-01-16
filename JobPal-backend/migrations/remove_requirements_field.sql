-- Migration: Remove unused 'requirements' field
-- Date: 2026-01-16
-- Description: 
--   Remove the old 'requirements' field which is not being used.
--   The 'job_requirements' field is the one being used for structured requirements.

-- Drop the unused 'requirements' column
ALTER TABLE jobs DROP COLUMN IF EXISTS requirements;

-- Verification query (run this to check the change):
-- DESCRIBE jobs;
