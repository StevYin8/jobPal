"""
Career Profile schemas for comprehensive user career information.
Note: Job preferences/intentions are now managed separately via JobIntention model.
"""
from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime


class Skill(BaseModel):
    """技能"""
    name: str = Field(..., description="技能名称")
    level: int = Field(default=3, ge=1, le=5, description="熟练度 1-5")
    category: Optional[str] = Field(None, description="技能分类: language, framework, tool, soft")


class Education(BaseModel):
    """教育经历"""
    id: str = Field(..., description="唯一ID")
    school: str = Field(..., description="学校名称")
    major: Optional[str] = Field(None, description="专业")
    degree: Optional[str] = Field(None, description="学历: high_school, associate, bachelor, master, phd")
    start_date: Optional[str] = Field(None, description="开始时间 YYYY-MM")
    end_date: Optional[str] = Field(None, description="结束时间 YYYY-MM，在读可为空")
    is_current: bool = Field(default=False, description="是否在读")
    description: Optional[str] = Field(None, description="描述")


class Experience(BaseModel):
    """工作经历"""
    id: str = Field(..., description="唯一ID")
    company: str = Field(..., description="公司名称")
    position: str = Field(..., description="职位")
    start_date: Optional[str] = Field(None, description="开始时间 YYYY-MM")
    end_date: Optional[str] = Field(None, description="结束时间 YYYY-MM")
    is_current: bool = Field(default=False, description="是否在职")
    description: Optional[str] = Field(None, description="工作描述")
    achievements: Optional[list[str]] = Field(None, description="主要成就")


class Project(BaseModel):
    """项目经历"""
    id: str = Field(..., description="唯一ID")
    name: str = Field(..., description="项目名称")
    role: Optional[str] = Field(None, description="担任角色")
    start_date: Optional[str] = Field(None, description="开始时间 YYYY-MM")
    end_date: Optional[str] = Field(None, description="结束时间 YYYY-MM")
    description: Optional[str] = Field(None, description="项目描述")
    highlights: Optional[list[str]] = Field(None, description="项目亮点")
    tech_stack: Optional[list[str]] = Field(None, description="技术栈")
    link: Optional[str] = Field(None, description="项目链接")


# JobPreference 已移至独立的 job_intention 模块
# 保留此类仅用于向后兼容，新代码请使用 JobIntention
class JobPreference(BaseModel):
    """求职意向（已废弃，请使用独立的 JobIntention 模块）"""
    job_type: Optional[str] = Field(None, description="求职类型: full_time, part_time, internship, freelance")
    work_cities: Optional[list[str]] = Field(None, description="工作城市列表")
    position: Optional[str] = Field(None, description="期望职位")
    salary_min: Optional[int] = Field(None, description="最低薪资(K)")
    salary_max: Optional[int] = Field(None, description="最高薪资(K)")
    custom_salary: Optional[str] = Field(None, description="自定义薪资")
    industries: Optional[list[str]] = Field(None, description="期望行业列表")
    remote_preference: Optional[str] = Field(None, description="远程偏好: onsite, remote, hybrid")
    available_date: Optional[str] = Field(None, description="可入职时间")


class CustomProfileSection(BaseModel):
    """自定义档案/简历模块"""
    id: str = Field(..., description="唯一ID")
    title: str = Field(..., max_length=80, description="模块标题")
    content: Optional[str] = Field(None, max_length=4000, description="模块内容")
    visible: bool = Field(default=True, description="是否进入简历")


class ResumeBuilderSettings(BaseModel):
    """专业简历编辑器状态"""
    template: Optional[str] = Field(None, description="简历模板")
    visibility: Optional[dict[str, bool]] = Field(None, description="内置模块显隐状态")
    section_order: Optional[list[str]] = Field(None, description="模块排序，含 custom:<id>")


class CareerProfile(BaseModel):
    """完整的职业档案（不含求职意向，求职意向已独立管理）"""
    # 基本信息
    real_name: Optional[str] = Field(None, max_length=80, description="真实姓名，用于职业档案和简历")
    avatar_url: Optional[str] = Field(None, description="头像 URL 或 data URL，用于职业档案和简历")
    headline: Optional[str] = Field(None, max_length=128, description="职业头衔/一句话介绍")
    bio: Optional[str] = Field(None, max_length=1000, description="个人简介")
    location: Optional[str] = Field(None, description="所在城市")
    years_of_experience: Optional[int] = Field(None, ge=0, description="工作年限")
    
    # 技能
    skills: Optional[list[Skill]] = Field(default=[], description="技能列表")
    
    # 教育经历
    educations: Optional[list[Education]] = Field(default=[], description="教育经历")
    
    # 工作经历
    experiences: Optional[list[Experience]] = Field(default=[], description="工作经历")
    
    # 项目经历
    projects: Optional[list[Project]] = Field(default=[], description="项目经历")
    
    # 求职意向 - 已废弃，保留仅为向后兼容
    # 新代码请使用独立的 /job-intention API
    job_preference: Optional[JobPreference] = Field(None, description="[已废弃] 求职意向，请使用独立的 JobIntention API")
    
    # 其他
    languages: Optional[list[str]] = Field(None, description="语言能力")
    certifications: Optional[list[str]] = Field(None, description="证书")
    social_links: Optional[dict[str, str]] = Field(None, description="社交链接 {platform: url}")
    custom_sections: Optional[list[CustomProfileSection]] = Field(default=[], description="自定义模块，如个人简介、所获荣誉等")
    resume_builder: Optional[ResumeBuilderSettings] = Field(None, description="Web 专业简历编辑器状态")

    # 元数据
    updated_at: Optional[datetime] = Field(None, description="最后更新时间")
    completeness: Optional[int] = Field(None, ge=0, le=100, description="档案完整度百分比")


class CareerProfileResponse(BaseModel):
    """职业档案响应"""
    user_id: int
    profile: CareerProfile


class UpdateCareerProfileRequest(BaseModel):
    """更新职业档案请求"""
    profile: CareerProfile
