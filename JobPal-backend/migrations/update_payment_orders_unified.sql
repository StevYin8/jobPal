-- 统一支付订单表迁移脚本
-- 支持所有支付方式: wechat, alipay, apple
-- 
-- 设计原则:
-- 1. users.is_pro 是唯一真相来源 - 检查用户是否是 Pro，只查这个字段
-- 2. payment_orders 只做交易记录 - 支付成功后更新 users 表

-- 为现有 payment_orders 表添加新字段 (如果字段已存在会报错，可忽略)

-- 1. 添加 original_product_id 字段
ALTER TABLE `payment_orders` ADD COLUMN `original_product_id` VARCHAR(128) NULL COMMENT '平台原始ID (Apple: com.jobpal.monthly.pro)' AFTER `product_name`;

-- 2. 添加 original_transaction_id 字段
ALTER TABLE `payment_orders` ADD COLUMN `original_transaction_id` VARCHAR(128) NULL COMMENT 'Apple 续费原始交易ID' AFTER `transaction_id`;

-- 3. 添加 subscription_start 字段
ALTER TABLE `payment_orders` ADD COLUMN `subscription_start` DATETIME NULL COMMENT '订阅开始时间' AFTER `original_transaction_id`;

-- 4. 添加 subscription_end 字段
ALTER TABLE `payment_orders` ADD COLUMN `subscription_end` DATETIME NULL COMMENT '订阅结束时间' AFTER `subscription_start`;

-- 5. 添加 environment 字段
ALTER TABLE `payment_orders` ADD COLUMN `environment` VARCHAR(32) NULL COMMENT 'sandbox or production (Apple)' AFTER `subscription_end`;

-- 6. 添加 platform 字段
ALTER TABLE `payment_orders` ADD COLUMN `platform` VARCHAR(32) NULL COMMENT 'ios, harmony, android' AFTER `environment`;

-- 7. 添加 raw_data 字段
ALTER TABLE `payment_orders` ADD COLUMN `raw_data` TEXT NULL COMMENT '完整交易数据 (JSON)' AFTER `platform`;

-- 8. 添加 updated_at 字段
ALTER TABLE `payment_orders` ADD COLUMN `updated_at` DATETIME NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP AFTER `created_at`;

-- 9. 修改 payment_method 字段长度和注释
ALTER TABLE `payment_orders` MODIFY COLUMN `payment_method` VARCHAR(32) NOT NULL COMMENT 'wechat, alipay, apple';

-- 10. 修改 product_id 字段长度和注释
ALTER TABLE `payment_orders` MODIFY COLUMN `product_id` VARCHAR(128) NOT NULL COMMENT '内部产品ID: monthly, quarterly, yearly, lifetime';

-- 11. 添加索引 (如果已存在会报错，可忽略)
ALTER TABLE `payment_orders` ADD INDEX `idx_payment_orders_transaction_id` (`transaction_id`);
ALTER TABLE `payment_orders` ADD INDEX `idx_payment_orders_original_transaction_id` (`original_transaction_id`);
ALTER TABLE `payment_orders` ADD INDEX `idx_payment_orders_platform` (`platform`);
