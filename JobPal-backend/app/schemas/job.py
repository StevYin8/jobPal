"""Pydantic schemas for Job-related API endpoints."""
from datetime import datetime
from typing import Optional, List
from pydantic import BaseModel, Field


class JobBase(BaseModel):
    """职位基础字段"""
    title: str = Field(..., description="职位名称", max_length=255)
    company: str = Field(..., description="公司名称", max_length=255)
    city: Optional[List[str]] = Field(None, description="工作城市列表")

    salary_min: Optional[int] = Field(None, description="最低月薪(元)", ge=0)
    salary_max: Optional[int] = Field(None, description="最高月薪(元)", ge=0)
    salary_raw: Optional[str] = Field(None, description="原始薪资文本")

    description: Optional[str] = Field(None, description="职位描述（原始JD全文）")
    benefits: Optional[str] = Field(None, description="福利待遇")

    company_intro: Optional[str] = Field(None, description="公司简介")
    job_requirements: Optional[str] = Field(None, description="求职/申请要求")
    job_responsibilities: Optional[str] = Field(None, description="岗位工作内容")

    company_size: Optional[str] = Field(None, description="公司规模")
    company_industry: Optional[str] = Field(None, description="公司行业")

    experience_required: Optional[str] = Field(None, description="经验要求")
    education_required: Optional[str] = Field(None, description="学历要求")
    job_type: Optional[str] = Field("full-time", description="工作类型")
    is_remote: Optional[bool] = Field(False, description="是否远程")

    tags: Optional[List[str]] = Field(None, description="职位标签")
    skills: Optional[List[str]] = Field(None, description="技能要求")


class JobCreate(JobBase):
    source: str = Field(..., description="数据来源", max_length=50)
    source_id: Optional[str] = Field(None, description="源平台职位ID")
    url: str = Field(..., description="原文链接")

    publisher_name: Optional[str] = Field(None, description="发布者姓名")
    pub_date: Optional[datetime] = Field(None, description="发布时间")

    contact_email: Optional[str] = Field(None, description="联系邮箱")
    contact_phone: Optional[str] = Field(None, description="联系电话")
    contact_wechat: Optional[str] = Field(None, description="微信号")
    application_url: Optional[str] = Field(None, description="官方投递链接")
    company_address: Optional[str] = Field(None, description="公司地址")


class JobUpdate(BaseModel):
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
    id: int
    source: str
    url: str
    publisher_name: Optional[str] = None
    pub_date: Optional[datetime] = None
    is_active: bool = True
    inactive_reason: Optional[str] = Field(None, description="下架/失效原因")
    link_check_status: Optional[str] = Field(None, description="链接检查状态")
    link_check_reason: Optional[str] = Field(None, description="链接检查详情")
    link_checked_at: Optional[datetime] = Field(None, description="最后链接检查时间")
    view_count: int = 0
    apply_count: int = 0
    created_at: Optional[datetime] = None
    title_normalized: Optional[str] = Field(None, description="标准化职位名称")
    company_normalized: Optional[str] = Field(None, description="标准化公司名称")
    search_quality_score: Optional[float] = Field(None, description="搜索质量分")

    contact_email: Optional[str] = Field(None, description="联系邮箱")
    contact_phone: Optional[str] = Field(None, description="联系电话")
    contact_wechat: Optional[str] = Field(None, description="微信号")
    application_url: Optional[str] = Field(None, description="官方投递链接")
    company_address: Optional[str] = Field(None, description="公司地址")

    class Config:
        from_attributes = True


class JobListItem(BaseModel):
    id: int
    title: str
    company: str
    city: Optional[List[str]] = None
    salary_min: Optional[int] = None
    salary_max: Optional[int] = None
    salary_raw: Optional[str] = None
    is_remote: bool = False
    tags: Optional[List[str]] = None
    skills: Optional[List[str]] = None
    source: str
    url: str
    pub_date: Optional[datetime] = None
    created_at: Optional[datetime] = None
    experience_required: Optional[str] = Field(None, description="经验要求")
    education_required: Optional[str] = Field(None, description="学历要求")
    company_size: Optional[str] = Field(None, description="公司规模")
    match_score: Optional[float] = Field(None, description="匹配分数 (0-100)")
    score_details: Optional[dict] = Field(None, description="分数详情")
    city_priority: Optional[int] = Field(None, description="城市优先级")
    match_reasons: Optional[List[str]] = Field(None, description="匹配原因列表")

    class Config:
        from_attributes = True


class JobListItemWithScore(JobListItem):
    match_score: float = Field(..., description="匹配分数 (0-100)")
    score_details: dict = Field(..., description="分数详情")
    city_priority: int = Field(..., description="城市优先级")


class JobSearchParams(BaseModel):
    keyword: Optional[str] = Field(None, description="搜索关键词")
    city: Optional[str] = Field(None, description="城市筛选")
    source: Optional[str] = Field(None, description="来源筛选")
    salary_min: Optional[int] = Field(None, description="最低薪资筛选")
    salary_max: Optional[int] = Field(None, description="最高薪资筛选")
    is_remote: Optional[bool] = Field(None, description="是否远程")
    days: Optional[int] = Field(30, description="最近N天发布", ge=1, le=90)
    page: int = Field(1, ge=1, description="页码")
    page_size: int = Field(20, ge=1, le=100, description="每页数量")


class JobSuggestionItem(BaseModel):
    text: str = Field(..., description="建议词")
    type: str = Field(..., description="建议类型：company/title/skill/city/correction")
    score: float = Field(0, description="建议分数")


class JobSuggestResponse(BaseModel):
    query: str
    suggestions: List[JobSuggestionItem] = Field(default_factory=list)
    corrected_query: Optional[str] = None


class JobListResponse(BaseModel):
    total: int = Field(..., description="总数")
    page: int = Field(..., description="当前页码")
    page_size: int = Field(..., description="每页数量")
    items: List[JobListItem] = Field(..., description="职位列表")
    has_more_in_city: Optional[bool] = Field(None, description="目标城市是否还有更多职位")
    other_city_count: Optional[int] = Field(None, description="其他城市职位数量")
    suggestions: Optional[List[str]] = Field(None, description="联想/纠错建议")
    corrected_query: Optional[str] = Field(None, description="纠错后的查询")
    fallback_reason: Optional[str] = Field(None, description="空结果兜底原因")
    query_log_id: Optional[int] = Field(None, description="搜索日志ID")


class UserIntention(BaseModel):
    position: Optional[str] = Field(None, description="目标岗位")
    work_cities: Optional[List[str]] = Field(None, description="目标城市列表")
    salary_min: Optional[int] = Field(None, description="期望最低月薪")
    salary_max: Optional[int] = Field(None, description="期望最高月薪")
    experience: Optional[str] = Field(None, description="工作经验")
    job_type: Optional[str] = Field(None, description="工作类型: full_time, part_time, freelance")


class ScrapeLogResponse(BaseModel):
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


class SearchQueryLogResponse(BaseModel):
    id: int
    query: str
    normalized_query: Optional[str] = None
    corrected_query: Optional[str] = None
    query_type: Optional[str] = None
    city: Optional[str] = None
    result_count: int = 0
    suggestion_count: int = 0
    zero_result: bool = False
    used_fallback: bool = False
    sort_version: Optional[str] = None
    latency_ms: Optional[int] = None
    created_at: Optional[datetime] = None

    class Config:
        from_attributes = True


class JobStatsResponse(BaseModel):
    total_jobs: int = Field(..., description="总职位数")
    active_jobs: int = Field(..., description="有效职位数")
    jobs_by_source: dict = Field(..., description="各来源职位数")
    jobs_by_city: dict = Field(..., description="各城市职位数")
    avg_salary_min: Optional[float] = Field(None, description="平均最低薪资")
    avg_salary_max: Optional[float] = Field(None, description="平均最高薪资")
    remote_jobs: int = Field(..., description="远程职位数")
    last_updated: Optional[datetime] = Field(None, description="最后更新时间")
