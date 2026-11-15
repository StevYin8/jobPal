"""
Application configuration using pydantic-settings.
All configuration is loaded from environment variables.
"""
import os
from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings

# 从 company_configs 导入公司池配置，保持单一数据源
from app.services.scraper.sources.company_configs import (
    COMPANY_P0_IDS,
    COMPANY_P1_IDS,
    COMPANY_BATCHES,
)

# 批次配置从 COMPANY_BATCHES 导出
DEFAULT_COMPANY_BATCH_IDS = {
    batch_name: ",".join(company_ids)
    for batch_name, company_ids in COMPANY_BATCHES.items()
}
DEFAULT_COMPANY_BATCH_SOURCES = ",".join(COMPANY_BATCHES.keys())
DEFAULT_COMPANY_BATCH_A_IDS = ",".join(COMPANY_BATCHES["companies_batch_a"])
DEFAULT_COMPANY_BATCH_B_IDS = ",".join(COMPANY_BATCHES["companies_batch_b"])
DEFAULT_COMPANY_BATCH_C_IDS = ",".join(COMPANY_BATCHES["companies_batch_c"])
DEFAULT_ACTIVE_COMPANY_IDS = ",".join(COMPANY_P0_IDS + COMPANY_P1_IDS)
PROJECT_ROOT = Path(__file__).resolve().parents[1]


class Settings(BaseSettings):
    """Application settings loaded from environment variables."""

    # Database - 通过 pydantic-settings 从 .env 文件或环境变量加载
    # 修正后的 RDS 地址（注意末尾有 9o）
    db_url: str = "mysql+pymysql://stevyin8:Stev970425%40@rm-bp1dk0emp38whi3z39o.mysql.rds.aliyuncs.com:3306/jobpal-backend"
    
    # SSH 隧道配置（本地开发时使用）
    # 设置 use_ssh_tunnel=true 启用 SSH 隧道连接
    # 如果你的网络可以直接访问 RDS，设置为 false
    # 如果需要通过跳板机访问 RDS，设置为 true（需要安装 sshtunnel: pip install sshtunnel）
    use_ssh_tunnel: bool = True  # 默认启用 SSH 隧道（本地开发需要）
    ssh_host: str = "120.55.96.42"
    ssh_port: int = 22
    ssh_user: str = "root"
    ssh_pkey: str = "/Users/stev/.ssh/github_actions_deploy"
    ssh_passphrase: str = "Stev970425@"
    
    # DashScope API
    dashscope_api_key: str = "sk-9fb7e991014d432f880057fcb5a6c442"
    
    # AI Usage Limits (Free Tier)
    # 免费用户：每月最多 15 次 AI 调用
    ai_monthly_call_limit_free: int = 15
    # 目前不再按 token 做限制，保留字段以兼容旧逻辑
    ai_monthly_tokens_limit_free: int = 0
    ai_monthly_cost_limit_free: float = 8.0  # 月度成本上限（元），用于风控
    
    # AI Usage Limits (Pro Tier)
    # Pro 用户：高调用上限 + 成本风控
    ai_monthly_call_limit_pro: int = 3000
    ai_monthly_cost_limit_pro: float = 12.0  # 月成本上限 12 元
    
    # AI Model 分层配置
    # 普通 AI Chat：qwen3.6-plus（关闭 thinking，优先低延迟）
    # 简历优化：qwen3.6-max-preview（高质量）
    # 其他 Pro 专用高质量任务：qwen3.6-max-preview → qwen3.6-plus（降级/兜底）
    ai_model_name: str = "qwen3.6-plus"  # 默认模型（免费用户）
    ai_chat_model: str = "qwen3.6-plus"  # 普通 AI Chat 模型（低延迟）
    ai_resume_strongest_model: str = "qwen3.6-max-preview"  # 简历优化固定最强模型（不降级）
    ai_model_pro_primary: str = "qwen3.6-max-preview"  # Pro 用户主模型
    ai_model_pro_fallback: str = "qwen3.6-plus"  # Pro 用户降级模型
    ai_model_pro_budget: str = "qwen3.6-plus"  # Pro 用户兜底模型
    ai_jd_parse_model: str = "qwen3.6-plus"  # JD 解析专用模型
    ai_scraper_model: str = "qwen3.6-plus"  # 爬虫解析模型（批量，成本优先）
    ai_embedding_model: str = "text-embedding-v4"  # jojo RAG 向量检索模型
    memory_maintenance_enabled: bool = True
    memory_maintenance_run_in_web: bool = True
    memory_maintenance_hour: int = 3
    memory_maintenance_minute: int = 30
    memory_maintenance_batch_size: int = 100
    
    # AI Model pricing（元 / 百万 token）
    # 用于根据 token 数计算调用成本
    ai_model_pricing: dict = {
        "qwen3.6-plus": {"input": 0.8, "output": 2.0},
        "qwen3.6-max-preview": {"input": 8.5, "output": 42.0},
        "deepseek-v3": {"input": 0.5, "output": 2.0},
        "deepseek-v3.2": {"input": 0.5, "output": 2.0},
    }
    
    # Pro 用户风控配置（静默降级，不中断服务）
    # 月成本阈值（基于 ai_monthly_cost_limit_pro = 12 元）
    pro_cost_tier_max: float = 0.8       # <80% 用 qwen3.6-max-preview
    pro_cost_tier_plus: float = 1.5      # 80%-150% 降级到 qwen3.6-plus
    # 日成本阈值
    pro_daily_cost_tier_plus: float = 2.0   # 日成本 >2元 降级到 plus
    pro_daily_cost_tier_flash: float = 5.0  # 日成本 >5元 降级到 flash
    # 频率阈值（每分钟请求数）
    pro_rate_tier_plus: int = 10    # >10次/分钟 降级到 plus
    pro_rate_tier_flash: int = 20   # >20次/分钟 降级到 flash
    pro_rate_tier_block: int = 30   # >30次/分钟 阻止（疑似攻击）
    
    # Application
    log_level: str = "info"
    allow_origins: str = "*"
    
    # Redis-backed risk controls. Leave redis_url empty for local/test fallback.
    redis_url: str = ""
    redis_key_prefix: str = "jobpal"
    redis_socket_timeout_seconds: float = 1.0

    # Public jobs anti-crawler controls
    public_jobs_rate_limit_enabled: bool = True
    public_jobs_ip_minute_limit: int = 60
    public_jobs_ip_hour_limit: int = 600
    public_jobs_device_minute_limit: int = 80
    public_jobs_ua_minute_limit: int = 120
    public_jobs_unauth_max_page: int = 10
    public_jobs_unauth_detail_daily_limit: int = 80
    public_jobs_unauth_apply_daily_limit: int = 20

    # Server
    host: str = "0.0.0.0"
    port: int = 8000
    
    # JWT Secret
    secret_key: str = "your-secret-key-change-in-production"
    # 测试环境兜底共享 token：若未配置 ADMIN_API_TOKEN，则使用该默认值
    admin_api_token: str = "jobpal-test-admin-2026"
    
    # 阿里云SMS配置
    aliyun_access_key_id: str = "LTAI5t7vPUjEaFEp8jH7Xcko"
    aliyun_access_key_secret: str = "jPDCKWXdH3OchgajkZN4uCcxgbBVpR"
    aliyun_sms_sign_name: str = "速通互联验证码"
    aliyun_sms_template_code: str = "SMS_328451305"

    # Email / SMTP 配置
    smtp_host: str = ""
    smtp_port: int = 465
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_from_email: str = ""
    smtp_from_name: str = "JobPal"
    smtp_use_tls: bool = False

    # Alibaba Cloud OSS for private resume files
    oss_access_key_id: str = ""
    oss_access_key_secret: str = ""
    oss_bucket: str = "jobpal-resumes-prod"
    oss_region: str = "oss-cn-beijing"
    oss_endpoint: str = "https://oss-cn-beijing.aliyuncs.com"
    oss_internal_endpoint: str = "https://oss-cn-beijing-internal.aliyuncs.com"
    oss_use_internal_endpoint: bool = False
    oss_public_bucket_domain: str = "jobpal-resumes-prod.oss-cn-beijing.aliyuncs.com"
    oss_signed_url_expires_seconds: int = 900
    resume_upload_max_mb: int = 12
    resume_storage_provider: str = "local"
    resume_local_storage_dir: str = "/tmp/jobpal-resumes"

    # 华为账号配置 (需要和客户端module.json5中的client_id一致) 
    
    huawei_client_id: str = "6917591987849697473"
    huawei_client_secret: str = "69A48A4E7AD4BD15AA0EE7C74DF9934B3980427DAD62F53C2A3C9BCA366C29CA"
    
    # OpenObserve (optional)
    openobserve_url: str = ""
    openobserve_org: str = "default"
    openobserve_stream: str = "jobpal"
    openobserve_user: str = ""
    openobserve_password: str = ""
    
    # Scraper Scheduler Configuration
    scraper_scheduler_enabled: bool = True
    scraper_run_in_web: bool = False
    scraper_run_on_start: bool = True
    scraper_timezone: str = "Asia/Shanghai"
    scraper_schedule_hour: int = 1
    scraper_schedule_minute: int = 0
    scraper_max_pages: int = 20
    scraper_fetch_details: bool = True
    scraper_max_days: int = 30
    scraper_proxy_url: str = ""

    # Staggered schedules
    scraper_schedule_companies: str = "0 1 * * *"  # legacy aggregate schedule (manual compatibility)
    scraper_schedule_companies_batch_a: str = "20 1 * * *"
    scraper_schedule_companies_batch_b: str = "20 3 * * *"
    scraper_schedule_companies_batch_c: str = "20 5 * * *"
    scraper_schedule_eleduck: str = "0 3 * * *"
    scraper_schedule_guopin: str = "0 4 * * *"
    scraper_schedule_daily_sequence: str = "0 0 * * *"
    job_link_health_schedule: str = "0 */6 * * *"
    job_link_health_auto_enabled: bool = True
    job_link_health_limit: int = 300
    job_link_health_concurrency: int = 8
    job_link_health_stale_hours: int = 24
    scraper_daily_sequence_sources: str = f"{DEFAULT_COMPANY_BATCH_SOURCES},guopin"
    scraper_schedule_jitter_minutes: int = 10
    scraper_enabled_sources: str = f"{DEFAULT_COMPANY_BATCH_SOURCES},guopin"
    
    # Mock sources (临时禁用，专注于公司扩容)
    scraper_mock_eleduck: bool = True
    scraper_mock_v2ex: bool = True

    # Runtime guardrails
    scraper_nice: int = 10
    scraper_expected_memory_max_mb: int = 900
    scraper_expected_cpu_quota_percent: int = 35
    scraper_expected_cpu_weight: int = 20
    scraper_lock_file: str = "/tmp/jobpal_scraper_worker.lock"
    scraper_lock_stale_after_seconds: int = 10800
    scraper_state_file: str = "/tmp/jobpal_scraper_state.json"
    scraper_running_log_stale_after_minutes: int = 120
    scraper_progress_file: str = ""

    # Preflight health gates
    scraper_health_cpu_5m_threshold_percent: float = 90.0
    scraper_health_cpu_resume_threshold_percent: float = 80.0
    scraper_health_memory_available_threshold_percent: float = 0.0
    scraper_health_load1_per_cpu_threshold: float = 999.0
    scraper_health_retry_delay_minutes: int = 30
    scraper_health_max_retries: int = 1

    # Round budgets
    scraper_budget_round_minutes: int = 20
    scraper_budget_company_timeout_seconds: int = 300
    scraper_company_max_pages: int = 2
    scraper_company_detail_sample_size: int = 3
    scraper_company_ids: str = DEFAULT_ACTIVE_COMPANY_IDS
    scraper_company_batch_a_ids: str = DEFAULT_COMPANY_BATCH_A_IDS
    scraper_company_batch_b_ids: str = DEFAULT_COMPANY_BATCH_B_IDS
    scraper_company_batch_c_ids: str = DEFAULT_COMPANY_BATCH_C_IDS
    scraper_eleduck_max_pages: int = 2
    scraper_eleduck_page_timeout_seconds: int = 300
    scraper_guopin_max_pages: int = 50
    scraper_guopin_page_timeout_seconds: int = 300
    scraper_guopin_detail_timeout_seconds: int = 60
    scraper_guopin_duplicate_page_stop_threshold: int = 3

    # Circuit breaker
    scraper_circuit_break_threshold: int = 3
    scraper_circuit_break_hours: int = 6
    scraper_low_load_divisor: int = 2
    scraper_peak_cpu_alert_percent: float = 80.0
    scraper_high_cpu_alert_streak: int = 2
    scraper_alert_webhook_url: str = ""
    scraper_alert_timeout_seconds: int = 3
    scraper_control_file: str = ""
    scraper_runtime_status_file: str = ""
    scraper_auto_enabled_sources: str = f"{DEFAULT_COMPANY_BATCH_SOURCES},guopin"
    scraper_schedule_preset_companies_batch_a: str = "daily"
    scraper_schedule_preset_companies_batch_b: str = "daily"
    scraper_schedule_preset_companies_batch_c: str = "daily"
    scraper_schedule_preset_eleduck: str = "daily"
    scraper_schedule_preset_guopin: str = "daily"
    
    # Durable Jojo tasks are opt-in and never replace legacy chat implicitly.
    jojo_runs_enabled: bool = False
    jojo_run_max_decisions: int = 12
    jojo_run_max_tools: int = 12
    jojo_run_max_model_calls: int = 16
    jojo_run_max_tokens: int = 80000
    jojo_run_max_cost: float = 1.0
    jojo_run_active_seconds: int = 180
    jojo_run_wait_days: int = 7

    class Config:
        env_file = (str(PROJECT_ROOT / ".env"), ".env")
        env_file_encoding = "utf-8"
        case_sensitive = False
        extra = "ignore"  # 忽略额外的环境变量


@lru_cache()
def get_settings() -> Settings:
    """Get cached settings instance."""
    return Settings()
