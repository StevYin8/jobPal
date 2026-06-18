"""
Job model for storing scraped job listings from various sources.
"""
from datetime import datetime
from sqlalchemy import (
    Column, BigInteger, Integer, String, DateTime, Text,
    Boolean, Index, JSON, Float
)
from sqlalchemy.dialects import mysql
from sqlalchemy.sql import func
from app.database import Base


LongText = Text().with_variant(mysql.LONGTEXT(), "mysql")


class Job(Base):
    """
    Jobs table for storing job listings scraped from various platforms.
    """
    __tablename__ = "jobs"

    id = Column(BigInteger, primary_key=True, autoincrement=True)

    # === 核心职位信息 ===
    title = Column(String(255), nullable=False, comment="职位名称")
    company = Column(String(255), nullable=False, comment="公司名称")
    city = Column(JSON, nullable=True, comment="工作城市(JSON数组，最多5个)")

    # === 搜索结构化字段 ===
    title_normalized = Column(String(255), nullable=True, comment="标准化职位名称")
    company_normalized = Column(String(255), nullable=True, comment="标准化公司名称")
    search_text = Column(LongText, nullable=True, comment="搜索聚合文本")
    search_quality_score = Column(Float, nullable=False, default=0.0, comment="搜索质量分")

    # === 薪资信息 ===
    salary_min = Column(Integer, nullable=True, comment="最低月薪(元)")
    salary_max = Column(Integer, nullable=True, comment="最高月薪(元)")
    salary_raw = Column(String(100), nullable=True, comment="原始薪资文本(如15-25k·14薪)")

    # === 职位详情 ===
    description = Column(LongText, nullable=True, comment="职位描述(原始JD全文)")
    benefits = Column(Text, nullable=True, comment="福利待遇")

    # === JD 结构化字段（从 description 提炼）===
    company_intro = Column(LongText, nullable=True, comment="公司简介")
    job_requirements = Column(LongText, nullable=True, comment="求职/申请要求")
    job_responsibilities = Column(LongText, nullable=True, comment="岗位工作内容/职责")

    # === 公司信息 ===
    company_size = Column(String(50), nullable=True, comment="公司规模(如100-499人)")
    company_industry = Column(String(100), nullable=True, comment="公司行业")

    # === 职位属性 ===
    experience_required = Column(String(50), nullable=True, comment="经验要求(如3-5年)")
    education_required = Column(String(50), nullable=True, comment="学历要求(如本科)")
    job_type = Column(String(50), nullable=True, default="full-time", comment="工作类型: full-time, part-time, intern")
    is_remote = Column(Boolean, default=False, comment="是否支持远程")

    # === 标签与技能 ===
    tags = Column(JSON, nullable=True, comment="职位标签(JSON数组)")
    skills = Column(JSON, nullable=True, comment="技能要求(JSON数组)")

    # === 来源信息 ===
    source = Column(String(50), nullable=False, index=True, comment="数据来源: v2ex, boss, lagou")
    source_id = Column(String(255), nullable=True, comment="源平台的职位ID")
    url = Column(String(1024), nullable=False, comment="原文链接")
    url_hash = Column(String(64), unique=True, nullable=False, comment="URL的MD5哈希(用于去重)")

    # === 发布信息 ===
    publisher_name = Column(String(100), nullable=True, comment="发布者姓名/昵称")
    pub_date = Column(DateTime, nullable=True, comment="职位发布时间")

    # === 联系方式 ===
    contact_email = Column(String(255), nullable=True, comment="联系邮箱")
    contact_phone = Column(String(50), nullable=True, comment="联系电话")
    contact_wechat = Column(String(100), nullable=True, comment="微信号")
    company_address = Column(String(500), nullable=True, comment="公司地址")
    application_url = Column(String(1024), nullable=True, comment="官方投递链接")

    # === 状态与元数据 ===
    is_active = Column(Boolean, default=True, comment="职位是否有效")
    inactive_reason = Column(String(100), nullable=True, comment="下架/失效原因")
    link_check_status = Column(String(30), nullable=True, comment="链接检查状态: unchecked, ok, invalid, error")
    link_check_reason = Column(String(255), nullable=True, comment="链接检查详情")
    link_checked_at = Column(DateTime(timezone=True), nullable=True, comment="最后链接检查时间")
    view_count = Column(Integer, default=0, comment="浏览次数")
    apply_count = Column(Integer, default=0, comment="申请次数")

    # === 系统字段 ===
    created_at = Column(DateTime(timezone=True), server_default=func.now(), comment="入库时间")
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), comment="更新时间")
    last_scraped_at = Column(DateTime(timezone=True), nullable=True, comment="最后爬取时间")

    __table_args__ = (
        Index('idx_jobs_city_source', 'city', 'source'),
        Index('idx_jobs_pub_date', 'pub_date'),
        Index('idx_jobs_salary', 'salary_min', 'salary_max'),
        Index('idx_jobs_remote', 'is_remote'),
        Index('idx_jobs_active', 'is_active'),
        Index('idx_jobs_title_normalized', 'title_normalized'),
        Index('idx_jobs_company_normalized', 'company_normalized'),
        Index('idx_jobs_search_quality_score', 'search_quality_score'),
        Index('idx_jobs_link_check_status', 'link_check_status'),
        Index('idx_jobs_link_checked_at', 'link_checked_at'),
    )

    def __repr__(self):
        return f"<Job(id={self.id}, title='{self.title}', company='{self.company}')>"

    def to_dict(self):
        """Convert job to dictionary for API response."""
        return {
            "id": self.id,
            "title": self.title,
            "company": self.company,
            "city": self.city,
            "title_normalized": self.title_normalized,
            "company_normalized": self.company_normalized,
            "search_text": self.search_text,
            "search_quality_score": self.search_quality_score,
            "salary_min": self.salary_min,
            "salary_max": self.salary_max,
            "salary_raw": self.salary_raw,
            "description": self.description,
            "benefits": self.benefits,
            "company_intro": self.company_intro,
            "job_requirements": self.job_requirements,
            "job_responsibilities": self.job_responsibilities,
            "company_size": self.company_size,
            "company_industry": self.company_industry,
            "experience_required": self.experience_required,
            "education_required": self.education_required,
            "job_type": self.job_type,
            "is_remote": self.is_remote,
            "tags": self.tags,
            "skills": self.skills,
            "source": self.source,
            "url": self.url,
            "publisher_name": self.publisher_name,
            "pub_date": self.pub_date.isoformat() if self.pub_date else None,
            "is_active": self.is_active,
            "inactive_reason": self.inactive_reason,
            "link_check_status": self.link_check_status,
            "link_check_reason": self.link_check_reason,
            "link_checked_at": self.link_checked_at.isoformat() if self.link_checked_at else None,
            "view_count": self.view_count,
            "apply_count": self.apply_count,
            "created_at": self.created_at.isoformat() if self.created_at else None,
        }


class JobScrapeLog(Base):
    """Log table for tracking scraping runs."""
    __tablename__ = "job_scrape_logs"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    source = Column(String(50), nullable=False, comment="数据来源")
    keyword = Column(String(100), nullable=True, comment="搜索关键词")
    city = Column(String(100), nullable=True, comment="搜索城市")
    total_found = Column(Integer, default=0, comment="发现职位数")
    new_added = Column(Integer, default=0, comment="新增职位数")
    updated = Column(Integer, default=0, comment="更新职位数")
    failed = Column(Integer, default=0, comment="失败数")
    status = Column(String(20), default="running", comment="状态: running, completed, failed")
    error_message = Column(Text, nullable=True, comment="错误信息")
    started_at = Column(DateTime(timezone=True), server_default=func.now())
    finished_at = Column(DateTime(timezone=True), nullable=True)
    duration_seconds = Column(Integer, nullable=True, comment="耗时(秒)")

    __table_args__ = (
        Index('idx_scrape_logs_source', 'source'),
        Index('idx_scrape_logs_started', 'started_at'),
    )

    def __repr__(self):
        return f"<JobScrapeLog(id={self.id}, source='{self.source}', status='{self.status}')>"


class SearchQueryLog(Base):
    """搜索查询日志，用于联想、纠错和后续搜索行为分析。"""
    __tablename__ = "search_query_logs"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    query = Column(String(255), nullable=False, comment="原始搜索词")
    normalized_query = Column(String(255), nullable=True, comment="标准化搜索词")
    corrected_query = Column(String(255), nullable=True, comment="纠错后的搜索词")
    query_type = Column(String(50), nullable=True, comment="查询类型")
    city = Column(String(100), nullable=True, comment="搜索城市")
    result_count = Column(Integer, default=0, comment="结果数量")
    suggestion_count = Column(Integer, default=0, comment="联想数量")
    zero_result = Column(Boolean, default=False, comment="是否 0 结果")
    used_fallback = Column(Boolean, default=False, comment="是否启用了兜底推荐")
    sort_version = Column(String(50), nullable=True, default="discover_v2", comment="排序版本")
    latency_ms = Column(Integer, nullable=True, comment="搜索耗时毫秒")
    created_at = Column(DateTime(timezone=True), server_default=func.now(), comment="创建时间")

    __table_args__ = (
        Index('idx_search_query_logs_query', 'query'),
        Index('idx_search_query_logs_normalized', 'normalized_query'),
        Index('idx_search_query_logs_created_at', 'created_at'),
        Index('idx_search_query_logs_query_type', 'query_type'),
    )

    def __repr__(self):
        return f"<SearchQueryLog(id={self.id}, query='{self.query}', result_count={self.result_count})>"


class CompanyProfile(Base):
    """Cached company profile shown in scraper candidate detail modals."""
    __tablename__ = "company_profiles"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    company_id = Column(String(100), unique=True, nullable=False, comment="JobPal公司ID")
    company_name = Column(String(255), nullable=False, comment="公司中文/展示名称")
    company_name_en = Column(String(255), nullable=True, comment="公司英文名")
    category = Column(String(50), nullable=True, comment="公司分类: state_owned/internet/ai/auto/real_estate/foreign等")
    title = Column(String(255), nullable=True, comment="画像标题")
    description = Column(LongText, nullable=True, comment="公司简介")
    image_url = Column(String(2048), nullable=True, comment="公司Logo URL")
    image_source = Column(String(100), nullable=True, comment="Logo来源类型")
    source_url = Column(String(2048), nullable=True, comment="简介来源页面")
    source_label = Column(String(100), nullable=True, comment="来源展示名")
    confidence = Column(String(30), nullable=False, default="low", comment="可信度: high/medium/low")
    status = Column(String(30), nullable=False, default="pending", comment="状态: pending/ok/unavailable/failed")
    review_status = Column(String(30), nullable=False, default="auto", comment="审核状态: auto/approved/rejected")
    error_message = Column(Text, nullable=True, comment="最近抓取错误")
    raw_payload = Column(JSON, nullable=True, comment="抓取原始结构化数据")
    fetched_at = Column(DateTime(timezone=True), nullable=True, comment="最近抓取时间")
    expires_at = Column(DateTime(timezone=True), nullable=True, comment="缓存过期时间")
    created_at = Column(DateTime(timezone=True), server_default=func.now(), comment="创建时间")
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), comment="更新时间")

    __table_args__ = (
        Index("idx_company_profiles_company_id", "company_id"),
        Index("idx_company_profiles_status", "status"),
        Index("idx_company_profiles_expires_at", "expires_at"),
        Index("idx_company_profiles_review_status", "review_status"),
        Index("idx_company_profiles_category", "category"),
    )

    def __repr__(self):
        return f"<CompanyProfile(company_id='{self.company_id}', status='{self.status}')>"
