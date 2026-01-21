"""
Job model for storing scraped job listings from various sources.
"""
from datetime import datetime
from sqlalchemy import (
    Column, BigInteger, Integer, String, DateTime, Text, 
    Boolean, Index, JSON
)
from sqlalchemy.sql import func
from app.database import Base


class Job(Base):
    """
    Jobs table for storing job listings scraped from various platforms.
    
    Data Sources:
    - v2ex: V2EX 酷工作节点
    - boss: Boss直聘
    - lagou: 拉勾网
    - liepin: 猎聘
    - eleduck: 电鸭社区 (远程工作)
    """
    __tablename__ = "jobs"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    
    # === 核心职位信息 ===
    title = Column(String(255), nullable=False, comment="职位名称")
    company = Column(String(255), nullable=False, comment="公司名称")
    city = Column(JSON, nullable=True, comment="工作城市(JSON数组，最多5个)")
    district = Column(String(100), nullable=True, comment="工作区域")
    
    # === 薪资信息 ===
    salary_min = Column(Integer, nullable=True, comment="最低月薪(元)")
    salary_max = Column(Integer, nullable=True, comment="最高月薪(元)")
    salary_months = Column(Integer, nullable=True, default=12, comment="年薪月数(如14薪)")
    salary_raw = Column(String(100), nullable=True, comment="原始薪资文本(如15-25k·14薪)")
    salary_currency = Column(String(10), nullable=True, default='CNY', comment="薪资货币(CNY/USD/EUR等)")
    
    # === 职位详情 ===
    description = Column(Text, nullable=True, comment="职位描述(原始JD全文)")
    benefits = Column(Text, nullable=True, comment="福利待遇")
    
    # === JD 结构化字段（从 description 提炼）===
    company_intro = Column(Text, nullable=True, comment="公司简介")
    job_requirements = Column(Text, nullable=True, comment="求职/申请要求")
    job_responsibilities = Column(Text, nullable=True, comment="岗位工作内容/职责")
    
    # === 公司信息 ===
    company_size = Column(String(50), nullable=True, comment="公司规模(如100-499人)")
    company_industry = Column(String(100), nullable=True, comment="公司行业")
    company_stage = Column(String(50), nullable=True, comment="融资阶段(如A轮)")
    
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
    publisher_title = Column(String(100), nullable=True, comment="发布者职位")
    pub_date = Column(DateTime, nullable=True, comment="职位发布时间")
    
    # === 联系方式 ===
    contact_email = Column(String(255), nullable=True, comment="联系邮箱")
    contact_phone = Column(String(50), nullable=True, comment="联系电话")
    contact_wechat = Column(String(100), nullable=True, comment="微信号")
    company_address = Column(String(500), nullable=True, comment="公司地址")
    application_url = Column(String(1024), nullable=True, comment="官方投递链接")
    
    # === 状态与元数据 ===
    is_active = Column(Boolean, default=True, comment="职位是否有效")
    view_count = Column(Integer, default=0, comment="浏览次数")
    apply_count = Column(Integer, default=0, comment="申请次数")
    
    # === 系统字段 ===
    created_at = Column(DateTime(timezone=True), server_default=func.now(), comment="入库时间")
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), comment="更新时间")
    last_scraped_at = Column(DateTime(timezone=True), nullable=True, comment="最后爬取时间")

    # === 索引优化查询性能 ===
    __table_args__ = (
        # 复合索引：按城市和来源筛选
        Index('idx_jobs_city_source', 'city', 'source'),
        # 发布时间索引：用于获取最近30天的职位
        Index('idx_jobs_pub_date', 'pub_date'),
        # 薪资范围索引：用于薪资筛选
        Index('idx_jobs_salary', 'salary_min', 'salary_max'),
        # 远程工作索引
        Index('idx_jobs_remote', 'is_remote'),
        # 状态索引
        Index('idx_jobs_active', 'is_active'),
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
            "district": self.district,
            "salary_min": self.salary_min,
            "salary_max": self.salary_max,
            "salary_months": self.salary_months,
            "salary_raw": self.salary_raw,
            "description": self.description,
            "benefits": self.benefits,
            "company_intro": self.company_intro,
            "job_requirements": self.job_requirements,
            "job_responsibilities": self.job_responsibilities,
            "company_size": self.company_size,
            "company_industry": self.company_industry,
            "company_stage": self.company_stage,
            "experience_required": self.experience_required,
            "education_required": self.education_required,
            "job_type": self.job_type,
            "is_remote": self.is_remote,
            "tags": self.tags,
            "skills": self.skills,
            "source": self.source,
            "url": self.url,
            "publisher_name": self.publisher_name,
            "publisher_title": self.publisher_title,
            "pub_date": self.pub_date.isoformat() if self.pub_date else None,
            "is_active": self.is_active,
            "created_at": self.created_at.isoformat() if self.created_at else None,
        }


class JobScrapeLog(Base):
    """
    Log table for tracking scraping runs.
    Useful for monitoring and debugging.
    """
    __tablename__ = "job_scrape_logs"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    
    source = Column(String(50), nullable=False, comment="数据来源")
    keyword = Column(String(100), nullable=True, comment="搜索关键词")
    city = Column(String(100), nullable=True, comment="搜索城市")
    
    # 爬取结果
    total_found = Column(Integer, default=0, comment="发现职位数")
    new_added = Column(Integer, default=0, comment="新增职位数")
    updated = Column(Integer, default=0, comment="更新职位数")
    failed = Column(Integer, default=0, comment="失败数")
    
    # 状态
    status = Column(String(20), default="running", comment="状态: running, completed, failed")
    error_message = Column(Text, nullable=True, comment="错误信息")
    
    # 时间
    started_at = Column(DateTime(timezone=True), server_default=func.now())
    finished_at = Column(DateTime(timezone=True), nullable=True)
    duration_seconds = Column(Integer, nullable=True, comment="耗时(秒)")

    __table_args__ = (
        Index('idx_scrape_logs_source', 'source'),
        Index('idx_scrape_logs_started', 'started_at'),
    )

    def __repr__(self):
        return f"<JobScrapeLog(id={self.id}, source='{self.source}', status='{self.status}')>"

