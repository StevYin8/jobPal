-- 统一支付订单表迁移脚本 (直接执行版本)
-- 支持所有支付方式: wechat, alipay, apple
-- 
-- 注意: 每条语句单独执行，如果字段已存在会报 "Duplicate column name" 错误，忽略即可

-- 1. 添加 original_product_id 字段
ALTER TABLE `payment_orders` ADD COLUMN `original_product_id` VARCHAR(128) NULL COMMENT '平台原始ID (Apple: com.jobpal.monthly.pro)';

-- 2. 添加 original_transaction_id 字段
ALTER TABLE `payment_orders` ADD COLUMN `original_transaction_id` VARCHAR(128) NULL COMMENT 'Apple 续费原始交易ID';

-- 3. 添加 subscription_start 字段
ALTER TABLE `payment_orders` ADD COLUMN `subscription_start` DATETIME NULL COMMENT '订阅开始时间';

-- 4. 添加 subscription_end 字段
ALTER TABLE `payment_orders` ADD COLUMN `subscription_end` DATETIME NULL COMMENT '订阅结束时间';

-- 5. 添加 environment 字段
ALTER TABLE `payment_orders` ADD COLUMN `environment` VARCHAR(32) NULL COMMENT 'sandbox or production (Apple)';

-- 6. 添加 platform 字段
ALTER TABLE `payment_orders` ADD COLUMN `platform` VARCHAR(32) NULL COMMENT 'ios, harmony, android';

-- 7. 添加 raw_data 字段
ALTER TABLE `payment_orders` ADD COLUMN `raw_data` TEXT NULL COMMENT '完整交易数据 (JSON)';

-- 8. 添加 updated_at 字段
ALTER TABLE `payment_orders` ADD COLUMN `updated_at` DATETIME NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP;

-- 9. 修改 payment_method 字段
ALTER TABLE `payment_orders` MODIFY COLUMN `payment_method` VARCHAR(32) NOT NULL COMMENT 'wechat, alipay, apple';

-- 10. 修改 product_id 字段
ALTER TABLE `payment_orders` MODIFY COLUMN `product_id` VARCHAR(128) NOT NULL COMMENT '内部产品ID: monthly, quarterly, yearly, lifetime';
