-- 统一支付订单表迁移脚本 (安全版本)
-- 支持所有支付方式: wechat, alipay, apple
-- 
-- 设计原则:
-- 1. users.is_pro 是唯一真相来源 - 检查用户是否是 Pro，只查这个字段
-- 2. payment_orders 只做交易记录 - 支付成功后更新 users 表
--
-- 使用存储过程安全添加字段（如果不存在）

DELIMITER $$

-- 创建辅助存储过程：安全添加字段
DROP PROCEDURE IF EXISTS add_column_if_not_exists$$
CREATE PROCEDURE add_column_if_not_exists(
    IN table_name VARCHAR(64),
    IN column_name VARCHAR(64),
    IN column_definition VARCHAR(500)
)
BEGIN
    DECLARE column_exists INT DEFAULT 0;
    
    SELECT COUNT(*) INTO column_exists
    FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = table_name
      AND COLUMN_NAME = column_name;
    
    IF column_exists = 0 THEN
        SET @sql = CONCAT('ALTER TABLE `', table_name, '` ADD COLUMN `', column_name, '` ', column_definition);
        PREPARE stmt FROM @sql;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;
    END IF;
END$$

-- 创建辅助存储过程：安全添加索引
DROP PROCEDURE IF EXISTS add_index_if_not_exists$$
CREATE PROCEDURE add_index_if_not_exists(
    IN table_name VARCHAR(64),
    IN index_name VARCHAR(64),
    IN index_columns VARCHAR(500)
)
BEGIN
    DECLARE index_exists INT DEFAULT 0;
    
    SELECT COUNT(*) INTO index_exists
    FROM information_schema.STATISTICS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = table_name
      AND INDEX_NAME = index_name;
    
    IF index_exists = 0 THEN
        SET @sql = CONCAT('ALTER TABLE `', table_name, '` ADD INDEX `', index_name, '` (', index_columns, ')');
        PREPARE stmt FROM @sql;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;
    END IF;
END$$

DELIMITER ;

-- 执行迁移

-- 1. 添加 original_product_id 字段
CALL add_column_if_not_exists('payment_orders', 'original_product_id', 'VARCHAR(128) NULL COMMENT "平台原始ID (Apple: com.jobpal.monthly.pro)"');

-- 2. 添加 original_transaction_id 字段
CALL add_column_if_not_exists('payment_orders', 'original_transaction_id', 'VARCHAR(128) NULL COMMENT "Apple 续费原始交易ID"');

-- 3. 添加 subscription_start 字段
CALL add_column_if_not_exists('payment_orders', 'subscription_start', 'DATETIME NULL COMMENT "订阅开始时间"');

-- 4. 添加 subscription_end 字段
CALL add_column_if_not_exists('payment_orders', 'subscription_end', 'DATETIME NULL COMMENT "订阅结束时间"');

-- 5. 添加 environment 字段
CALL add_column_if_not_exists('payment_orders', 'environment', 'VARCHAR(32) NULL COMMENT "sandbox or production (Apple)"');

-- 6. 添加 platform 字段
CALL add_column_if_not_exists('payment_orders', 'platform', 'VARCHAR(32) NULL COMMENT "ios, harmony, android"');

-- 7. 添加 raw_data 字段
CALL add_column_if_not_exists('payment_orders', 'raw_data', 'TEXT NULL COMMENT "完整交易数据 (JSON)"');

-- 8. 添加 updated_at 字段
CALL add_column_if_not_exists('payment_orders', 'updated_at', 'DATETIME NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP');

-- 9. 修改 payment_method 字段
ALTER TABLE `payment_orders` MODIFY COLUMN `payment_method` VARCHAR(32) NOT NULL COMMENT 'wechat, alipay, apple';

-- 10. 修改 product_id 字段
ALTER TABLE `payment_orders` MODIFY COLUMN `product_id` VARCHAR(128) NOT NULL COMMENT '内部产品ID: monthly, quarterly, yearly, lifetime';

-- 11. 添加索引
CALL add_index_if_not_exists('payment_orders', 'idx_payment_orders_transaction_id', '`transaction_id`');
CALL add_index_if_not_exists('payment_orders', 'idx_payment_orders_original_transaction_id', '`original_transaction_id`');
CALL add_index_if_not_exists('payment_orders', 'idx_payment_orders_platform', '`platform`');

-- 清理存储过程
DROP PROCEDURE IF EXISTS add_column_if_not_exists;
DROP PROCEDURE IF EXISTS add_index_if_not_exists;

-- 完成
SELECT 'Migration completed successfully!' AS result;
