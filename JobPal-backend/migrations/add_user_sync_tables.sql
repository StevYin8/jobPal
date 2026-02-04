-- Migration: Add user sync tables
-- Date: 2026-02-04
-- Description: Create tables for user data synchronization, remove legacy sync_data table
-- Database: MySQL 8.0+

-- Drop legacy sync_data table (replaced by new structured tables)
DROP TABLE IF EXISTS sync_data;

-- User Jobs table
CREATE TABLE IF NOT EXISTS user_jobs (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NOT NULL,
    client_id VARCHAR(64) NOT NULL,
    company_name VARCHAR(255) NOT NULL,
    position VARCHAR(255) NOT NULL,
    status VARCHAR(50) NOT NULL DEFAULT 'wishlist',
    salary VARCHAR(100),
    location VARCHAR(255),
    description TEXT,
    notes TEXT,
    job_url VARCHAR(1024),
    description_type VARCHAR(20) DEFAULT 'text',
    contact_person VARCHAR(100),
    contact_email VARCHAR(255),
    contact_phone VARCHAR(50),
    is_favorite TINYINT(1) DEFAULT 0,
    is_pinned TINYINT(1) DEFAULT 0,
    is_archived TINYINT(1) DEFAULT 0,
    is_deleted TINYINT(1) DEFAULT 0,
    selected_resume_id VARCHAR(64),
    application_date DATETIME,
    status_updated_at DATETIME,
    client_created_at DATETIME NOT NULL,
    client_updated_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_user_jobs_user_id (user_id),
    UNIQUE INDEX idx_user_jobs_user_client (user_id, client_id),
    INDEX idx_user_jobs_user_status (user_id, status),
    CONSTRAINT fk_user_jobs_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户求职记录表';

-- User Interviews table
CREATE TABLE IF NOT EXISTS user_interviews (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NOT NULL,
    client_id VARCHAR(64) NOT NULL,
    job_client_id VARCHAR(64) NOT NULL,
    company_name VARCHAR(255) NOT NULL,
    job_title VARCHAR(255),
    interview_type VARCHAR(50) NOT NULL,
    custom_type_name VARCHAR(100),
    interview_date DATETIME NOT NULL,
    start_time VARCHAR(20),
    end_time VARCHAR(20),
    location VARCHAR(500),
    notes TEXT,
    status VARCHAR(50) NOT NULL DEFAULT 'scheduled',
    result VARCHAR(50) DEFAULT 'none',
    feedback TEXT,
    is_added_to_calendar TINYINT(1) DEFAULT 0,
    is_deleted TINYINT(1) DEFAULT 0,
    client_created_at DATETIME NOT NULL,
    client_updated_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_user_interviews_user_id (user_id),
    UNIQUE INDEX idx_user_interviews_user_client (user_id, client_id),
    INDEX idx_user_interviews_job (user_id, job_client_id),
    CONSTRAINT fk_user_interviews_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户面试记录表';

-- User Chat Sessions table
CREATE TABLE IF NOT EXISTS user_chat_sessions (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NOT NULL,
    client_id VARCHAR(64) NOT NULL,
    title VARCHAR(255),
    persona_type VARCHAR(50) DEFAULT 'eunuch_mode',
    messages_json LONGTEXT,
    is_deleted TINYINT(1) DEFAULT 0,
    client_created_at DATETIME NOT NULL,
    client_updated_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_user_chat_sessions_user_id (user_id),
    UNIQUE INDEX idx_user_chat_sessions_user_client (user_id, client_id),
    CONSTRAINT fk_user_chat_sessions_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='AI聊天会话表';

-- User Resumes table
CREATE TABLE IF NOT EXISTS user_resumes (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NOT NULL,
    client_id VARCHAR(64) NOT NULL,
    name VARCHAR(255) NOT NULL,
    file_type VARCHAR(20),
    file_size VARCHAR(50),
    is_default TINYINT(1) DEFAULT 0,
    is_deleted TINYINT(1) DEFAULT 0,
    last_updated DATETIME,
    client_created_at DATETIME NOT NULL,
    client_updated_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_user_resumes_user_id (user_id),
    UNIQUE INDEX idx_user_resumes_user_client (user_id, client_id),
    CONSTRAINT fk_user_resumes_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户简历表';

-- User MBTI Results table
CREATE TABLE IF NOT EXISTS user_mbti_results (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NOT NULL,
    client_id VARCHAR(64) NOT NULL,
    mbti_type VARCHAR(10) NOT NULL,
    e_score INT DEFAULT 0,
    i_score INT DEFAULT 0,
    s_score INT DEFAULT 0,
    n_score INT DEFAULT 0,
    t_score INT DEFAULT 0,
    f_score INT DEFAULT 0,
    j_score INT DEFAULT 0,
    p_score INT DEFAULT 0,
    is_deleted TINYINT(1) DEFAULT 0,
    test_date DATETIME NOT NULL,
    client_created_at DATETIME NOT NULL,
    client_updated_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_user_mbti_results_user_id (user_id),
    UNIQUE INDEX idx_user_mbti_results_user_client (user_id, client_id),
    CONSTRAINT fk_user_mbti_results_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='MBTI测评结果表';

-- Sync Metadata table
CREATE TABLE IF NOT EXISTS sync_metadata (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE,
    last_sync_at DATETIME,
    last_upload_at DATETIME,
    last_download_at DATETIME,
    total_jobs INT DEFAULT 0,
    total_interviews INT DEFAULT 0,
    total_chat_sessions INT DEFAULT 0,
    total_resumes INT DEFAULT 0,
    total_mbti_results INT DEFAULT 0,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_sync_metadata_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='同步元数据表';
