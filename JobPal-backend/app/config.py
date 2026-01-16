"""
Application configuration using pydantic-settings.
All configuration is loaded from environment variables.
"""
import os
from pydantic_settings import BaseSettings
from functools import lru_cache


class Settings(BaseSettings):
    """Application settings loaded from environment variables."""
    
    # Database - 优先使用环境变量
    db_url: str = os.getenv("DB_URL", "mysql+pymysql://stevyin8:REDACTED@localhost:3306/jobpal-backend")
    
    # DashScope API
    dashscope_api_key: str = ""
    
    # AI Usage Limits (Free Tier)
    ai_monthly_call_limit_free: int = 15
    ai_monthly_tokens_limit_free: int = 50000
    
    # AI Model
    ai_model_name: str = "deepseek-v3.2"  # 通用模型（聊天、简历优化等）
    ai_jd_parse_model: str = "deepseek-v3.2"  # JD 解析专用模型
    
    # Application
    log_level: str = "info"
    allow_origins: str = "*"
    
    # Server
    host: str = "0.0.0.0"
    port: int = 8000
    
    # JWT Secret
    secret_key: str = ""
    
    # 阿里云SMS配置
    aliyun_access_key_id: str = ""
    aliyun_access_key_secret: str = ""
    aliyun_sms_sign_name: str = "速通互联验证码"
    aliyun_sms_template_code: str = "SMS_328451305"
    
    # 华为账号配置 (需要和客户端module.json5中的client_id一致) 
    
    huawei_client_id: str = "6917591987849697473"
    huawei_client_secret: str = ""
    
    # OpenObserve (optional)
    openobserve_url: str = ""
    openobserve_org: str = "default"
    openobserve_stream: str = "jobpal"
    openobserve_user: str = ""
    openobserve_password: str = ""
    
    # Scraper Scheduler Configuration
    scraper_scheduler_enabled: bool = True  # Enable/disable scheduler
    scraper_schedule_hour: int = 1          # Run at 1:00 AM (0-23)
    scraper_schedule_minute: int = 0        # Minute (0-59)
    scraper_max_pages: int = 20             # Max pages per source
    scraper_fetch_details: bool = True      # Fetch job details
    scraper_max_days: int = 30              # Keep jobs from last N days
    scraper_proxy_url: str = ""             # Optional proxy URL
    
    class Config:
        env_file = ".env"
        env_file_encoding = "utf-8"
        case_sensitive = False
        extra = "ignore"  # 忽略额外的环境变量


@lru_cache()
def get_settings() -> Settings:
    """Get cached settings instance."""
    return Settings()
