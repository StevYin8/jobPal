-- Migration: Drop redundant fields from jobs table
-- Fields removed: district, salary_months, company_stage, publisher_title, salary_currency
-- Date: 2026-02-10

ALTER TABLE jobs
    DROP COLUMN district,
    DROP COLUMN salary_months,
    DROP COLUMN company_stage,
    DROP COLUMN publisher_title,
    DROP COLUMN salary_currency;
