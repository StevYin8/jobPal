"""
Pydantic schemas for Job-related API endpoints.
"""
from datetime import datetime
from typing import Optional, List
from pydantic import BaseModel, Field, HttpUrl


# === 基础 Schema ===

class JobBase(BaseModel):
    """职位基础字段"""
    title: str = Field(..., description="职位名称", max_length=255)
    company: str = Field(..., description="公司名称", max_length=255)
    city: Optional[List[str]] = Field(None, description="工作城市列表")
    district: Optional[str] = Field(None, description="工作区域", max_length=100)
    
    salary_min: Optional[int] = Field(None, description="最低月薪(元)", ge=0)
    salary_max: Optional[int] = Field(None, description="最高月薪(元)", ge=0)
    salary_months: Optional[int] = Field(12, description="年薪月数", ge=1, le=24)
    salary_raw: Optional[str] = Field(None, description="原始薪资文本")
    
    description: Optional[str] = Field(None, description="职位描述（原始JD全文）")
    benefits: Optional[str] = Field(None, description="福利待遇")
    
    # JD 结构化字段
    company_intro: Optional[str] = Field(None, description="公司简介")
    job_requirements: Optional[str] = Field(None, description="求职/申请要求")
    job_responsibilities: Optional[str] = Field(None, description="岗位工作内容")
    
    company_size: Optional[str] = Field(None, description="公司规模")
    company_industry: Optional[str] = Field(None, description="公司行业")
    company_stage: Optional[str] = Field(None, description="融资阶段")
    
    experience_required: Optional[str] = Field(None, description="经验要求")
    education_required: Optional[str] = Field(None, description="学历要求")
    job_type: Optional[str] = Field("full-time", description="工作类型")
    is_remote: Optional[bool] = Field(False, description="是否远程")
    
    tags: Optional[List[str]] = Field(None, description="职位标签")
    skills: Optional[List[str]] = Field(None, description="技能要求")


class JobCreate(JobBase):
    """创建职位时的输入 Schema（爬虫使用）"""
    source: str = Field(..., description="数据来源", max_length=50)
    source_id: Optional[str] = Field(None, description="源平台职位ID")
    url: str = Field(..., description="原文链接")
    
    publisher_name: Optional[str] = Field(None, description="发布者姓名")
    publisher_title: Optional[str] = Field(None, description="发布者职位")
    pub_date: Optional[datetime] = Field(None, description="发布时间")
    
    # 联系方式（从 JD 中提取）
    contact_email: Optional[str] = Field(None, description="联系邮箱")
    contact_phone: Optional[str] = Field(None, description="联系电话")
    contact_wechat: Optional[str] = Field(None, description="微信号")
    application_url: Optional[str] = Field(None, description="官方投递链接")
    company_address: Optional[str] = Field(None, description="公司地址")


class JobUpdate(BaseModel):
    """更新职位时的输入 Schema"""
    title: Optional[str] = None
    company: Optional[str] = None
    city: Optional[List[str]] = None
    salary_min: Optional[int] = None
    salary_max: Optional[int] = None
    description: Optional[str] = None
    is_active: Optional[bool] = None
    tags: Optional[List[str]] = None
    skills: Optional[List[str]] = None


class JobResponse(JobBase):
    """API 返回的职位详情"""
    id: int
    source: str
    url: str
    publisher_name: Optional[str] = None
    publisher_title: Optional[str] = None
    pub_date: Optional[datetime] = None
    is_active: bool = True
    view_count: int = 0
    apply_count: int = 0
    created_at: Optional[datetime] = None
    
    # 联系方式
    contact_email: Optional[str] = Field(None, description="联系邮箱")
    contact_phone: Optional[str] = Field(None, description="联系电话")
    contact_wechat: Optional[str] = Field(None, description="微信号")
    application_url: Optional[str] = Field(None, description="官方投递链接")
    company_address: Optional[str] = Field(None, description="公司地址")
    
    class Config:
        from_attributes = True


class JobListItem(BaseModel):
    """列表中的职位摘要（不含完整描述）"""
    id: int
    title: str
    company: str
    city: Optional[List[str]] = None
    salary_min: Optional[int] = None
    salary_max: Optional[int] = None
    salary_raw: Optional[str] = None
    is_remote: bool = False
    tags: Optional[List[str]] = None
    source: str
    url: str
    pub_date: Optional[datetime] = None
    
    class Config:
        from_attributes = True


# === 查询参数 Schema ===

class JobSearchParams(BaseModel):
    """职位搜索参数"""
    keyword: Optional[str] = Field(None, description="搜索关键词")
    city: Optional[str] = Field(None, description="城市筛选")
    source: Optional[str] = Field(None, description="来源筛选")
    salary_min: Optional[int] = Field(None, description="最低薪资筛选")
    salary_max: Optional[int] = Field(None, description="最高薪资筛选")
    is_remote: Optional[bool] = Field(None, description="是否远程")
    days: Optional[int] = Field(30, description="最近N天发布", ge=1, le=90)
    
    page: int = Field(1, ge=1, description="页码")
    page_size: int = Field(20, ge=1, le=100, description="每页数量")


class JobListResponse(BaseModel):
    """职位列表响应"""
    total: int = Field(..., description="总数")
    page: int = Field(..., description="当前页码")
    page_size: int = Field(..., description="每页数量")
    items: List[JobListItem] = Field(..., description="职位列表")


# === 爬虫日志 Schema ===

class ScrapeLogResponse(BaseModel):
    """爬虫日志响应"""
    id: int
    source: str
    keyword: Optional[str] = None
    city: Optional[str] = None
    total_found: int = 0
    new_added: int = 0
    updated: int = 0
    failed: int = 0
    status: str
    error_message: Optional[str] = None
    started_at: Optional[datetime] = None
    finished_at: Optional[datetime] = None
    duration_seconds: Optional[int] = None
    
    class Config:
        from_attributes = True


# === 统计 Schema ===

class JobStatsResponse(BaseModel):
    """职位统计响应"""
    total_jobs: int = Field(..., description="总职位数")
    active_jobs: int = Field(..., description="有效职位数")
    jobs_by_source: dict = Field(..., description="各来源职位数")
    jobs_by_city: dict = Field(..., description="各城市职位数")
    avg_salary_min: Optional[float] = Field(None, description="平均最低薪资")
    avg_salary_max: Optional[float] = Field(None, description="平均最高薪资")
    remote_jobs: int = Field(..., description="远程职位数")
    last_updated: Optional[datetime] = Field(None, description="最后更新时间")

