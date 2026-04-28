-- 为ai_usage_monthly表添加total_cost字段，用于AI成本风控
-- 执行时间：2026-02-03

-- 添加total_cost字段到ai_usage_monthly表
ALTER TABLE ai_usage_monthly 
ADD COLUMN total_cost DECIMAL(10, 6) NOT NULL DEFAULT 0 COMMENT '累计成本（元）';

-- 初始化Qwen3系列模型定价数据（阿里云百炼 DashScope）
-- 价格单位：元/百万token
INSERT INTO ai_model_pricing (model_code, model_name, provider, input_price, output_price, max_input_tokens, is_active, notes, created_at, updated_at)
VALUES 
    ('qwen3.6-plus', '通义千问3.6-Plus', 'dashscope', 0.8, 2.0, 131072, 1, '当前统一通用模型', NOW(), NOW()),
    ('qwen3.6-max-preview', '通义千问3.6-Max-Preview', 'dashscope', 8.5, 42.0, 131072, 1, '当前高质量模型', NOW(), NOW()),
    ('qwen-turbo', '通义千问-Turbo', 'dashscope', 0.3, 0.6, 131072, 1, 'Qwen2系列快速模型', NOW(), NOW()),
    ('qwen-max', '通义千问-Max', 'dashscope', 4.0, 12.0, 32768, 1, 'Qwen2系列旗舰模型', NOW(), NOW()),
    ('deepseek-v3', 'DeepSeek V3', 'dashscope', 0.5, 2.0, 65536, 1, 'DeepSeek V3通用模型', NOW(), NOW()),
    ('deepseek-v3.2', 'DeepSeek V3.2', 'dashscope', 0.5, 2.0, 65536, 1, 'DeepSeek V3.2增强版', NOW(), NOW())
ON DUPLICATE KEY UPDATE
    input_price = VALUES(input_price),
    output_price = VALUES(output_price),
    model_name = VALUES(model_name),
    updated_at = NOW();
