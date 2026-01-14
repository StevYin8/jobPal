-- Create jobs table
CREATE TABLE IF NOT EXISTS jobs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    
    -- 核心职位信息
    title VARCHAR(255) NOT NULL,
    company VARCHAR(255) NOT NULL,
    city VARCHAR(100),
    district VARCHAR(100),
    
    -- 薪资信息
    salary_min INTEGER,
    salary_max INTEGER,
    salary_months INTEGER DEFAULT 12,
    salary_raw VARCHAR(100),
    
    -- 职位详情
    description TEXT,
    requirements TEXT,
    benefits TEXT,
    
    -- 公司信息
    company_size VARCHAR(50),
    company_industry VARCHAR(100),
    company_stage VARCHAR(50),
    
    -- 职位属性
    experience_required VARCHAR(50),
    education_required VARCHAR(50),
    job_type VARCHAR(50) DEFAULT 'full-time',
    is_remote BOOLEAN DEFAULT 0,
    
    -- 标签与技能 (JSON)
    tags TEXT,
    skills TEXT,
    
    -- 来源信息
    source VARCHAR(50) NOT NULL,
    source_id VARCHAR(255),
    url VARCHAR(1024) NOT NULL,
    url_hash VARCHAR(64) NOT NULL UNIQUE,
    
    -- 发布者信息
    publisher_name VARCHAR(100),
    publisher_title VARCHAR(100),
    pub_date DATETIME,
    
    -- 状态与元数据
    is_active BOOLEAN DEFAULT 1,
    view_count INTEGER DEFAULT 0,
    apply_count INTEGER DEFAULT 0,
    
    -- 系统字段
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME,
    last_scraped_at DATETIME
);

-- 创建索引
CREATE INDEX IF NOT EXISTS idx_jobs_source ON jobs(source);
CREATE INDEX IF NOT EXISTS idx_jobs_city_source ON jobs(city, source);
CREATE INDEX IF NOT EXISTS idx_jobs_pub_date ON jobs(pub_date);
CREATE INDEX IF NOT EXISTS idx_jobs_salary ON jobs(salary_min, salary_max);
CREATE INDEX IF NOT EXISTS idx_jobs_remote ON jobs(is_remote);
CREATE INDEX IF NOT EXISTS idx_jobs_active ON jobs(is_active);

-- Create job_scrape_logs table
CREATE TABLE IF NOT EXISTS job_scrape_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    source VARCHAR(50) NOT NULL,
    keyword VARCHAR(100),
    city VARCHAR(100),
    
    -- 爬取结果
    total_found INTEGER DEFAULT 0,
    new_added INTEGER DEFAULT 0,
    updated INTEGER DEFAULT 0,
    failed INTEGER DEFAULT 0,
    
    -- 状态
    status VARCHAR(20) DEFAULT 'running',
    error_message TEXT,
    
    -- 时间
    started_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    finished_at DATETIME,
    duration_seconds INTEGER
);

CREATE INDEX IF NOT EXISTS idx_scrape_logs_source ON job_scrape_logs(source);
CREATE INDEX IF NOT EXISTS idx_scrape_logs_started ON job_scrape_logs(started_at);

