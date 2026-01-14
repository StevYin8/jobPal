-- MySQL script to create jobs and job_scrape_logs tables
-- Run this directly in MySQL client or database GUI

-- Create jobs table
CREATE TABLE IF NOT EXISTS jobs (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    
    -- 核心职位信息
    title VARCHAR(255) NOT NULL COMMENT '职位名称',
    company VARCHAR(255) NOT NULL COMMENT '公司名称',
    city VARCHAR(100) COMMENT '工作城市',
    district VARCHAR(100) COMMENT '工作区域',
    
    -- 薪资信息
    salary_min INT COMMENT '最低月薪(元)',
    salary_max INT COMMENT '最高月薪(元)',
    salary_months INT DEFAULT 12 COMMENT '年薪月数',
    salary_raw VARCHAR(100) COMMENT '原始薪资文本',
    
    -- 职位详情
    description TEXT COMMENT '职位描述',
    requirements TEXT COMMENT '任职要求',
    benefits TEXT COMMENT '福利待遇',
    
    -- 公司信息
    company_size VARCHAR(50) COMMENT '公司规模',
    company_industry VARCHAR(100) COMMENT '公司行业',
    company_stage VARCHAR(50) COMMENT '融资阶段',
    
    -- 职位属性
    experience_required VARCHAR(50) COMMENT '经验要求',
    education_required VARCHAR(50) COMMENT '学历要求',
    job_type VARCHAR(50) DEFAULT 'full-time' COMMENT '工作类型',
    is_remote TINYINT(1) DEFAULT 0 COMMENT '是否远程',
    
    -- 标签与技能 (JSON)
    tags JSON COMMENT '职位标签',
    skills JSON COMMENT '技能要求',
    
    -- 来源信息
    source VARCHAR(50) NOT NULL COMMENT '数据来源',
    source_id VARCHAR(255) COMMENT '源平台职位ID',
    url VARCHAR(1024) NOT NULL COMMENT '原文链接',
    url_hash VARCHAR(64) NOT NULL UNIQUE COMMENT 'URL哈希(去重)',
    
    -- 发布者信息
    publisher_name VARCHAR(100) COMMENT '发布者姓名',
    publisher_title VARCHAR(100) COMMENT '发布者职位',
    pub_date DATETIME COMMENT '发布时间',
    
    -- 状态与元数据
    is_active TINYINT(1) DEFAULT 1 COMMENT '是否有效',
    view_count INT DEFAULT 0 COMMENT '浏览次数',
    apply_count INT DEFAULT 0 COMMENT '申请次数',
    
    -- 系统字段
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '入库时间',
    updated_at DATETIME ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
    last_scraped_at DATETIME COMMENT '最后爬取时间',
    
    -- 索引
    INDEX idx_jobs_source (source),
    INDEX idx_jobs_city_source (city, source),
    INDEX idx_jobs_pub_date (pub_date),
    INDEX idx_jobs_salary (salary_min, salary_max),
    INDEX idx_jobs_remote (is_remote),
    INDEX idx_jobs_active (is_active)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci COMMENT='职位列表';

-- Create job_scrape_logs table
CREATE TABLE IF NOT EXISTS job_scrape_logs (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    source VARCHAR(50) NOT NULL COMMENT '数据来源',
    keyword VARCHAR(100) COMMENT '搜索关键词',
    city VARCHAR(100) COMMENT '搜索城市',
    
    -- 爬取结果
    total_found INT DEFAULT 0 COMMENT '发现职位数',
    new_added INT DEFAULT 0 COMMENT '新增职位数',
    updated INT DEFAULT 0 COMMENT '更新职位数',
    failed INT DEFAULT 0 COMMENT '失败数',
    
    -- 状态
    status VARCHAR(20) DEFAULT 'running' COMMENT '状态',
    error_message TEXT COMMENT '错误信息',
    
    -- 时间
    started_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    finished_at DATETIME,
    duration_seconds INT COMMENT '耗时(秒)',
    
    INDEX idx_scrape_logs_source (source),
    INDEX idx_scrape_logs_started (started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci COMMENT='爬虫日志';

-- Update alembic_version to record this migration
INSERT INTO alembic_version (version_num) VALUES ('20260113_000001')
ON DUPLICATE KEY UPDATE version_num = '20260113_000001';

