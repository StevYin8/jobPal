-- 精简 AI 相关数据库表
-- 执行前请备份数据！
-- 执行: mysql -u root -p jobpal-backend < drop_unused_ai_tables.sql

-- 删除 ai_usage_daily (22条记录，按月限流不需要日粒度)
DROP TABLE IF EXISTS ai_usage_daily;

-- 删除 ai_persona_usage_monthly (21条记录，可从 ai_logs 聚合)
DROP TABLE IF EXISTS ai_persona_usage_monthly;

-- 删除 ai_model_pricing (0条记录，价格已在 config.py)
DROP TABLE IF EXISTS ai_model_pricing;

-- 保留的表:
-- ai_logs: 详细调用日志 (138条)
-- ai_usage_monthly: 月度统计 (17条)
