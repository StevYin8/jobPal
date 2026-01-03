"""
JD (Job Description) related request/response schemas.
"""
from typing import List, Optional
from pydantic import BaseModel, Field
from enum import Enum


class MatchLevel(str, Enum):
    """Match level classification."""
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"


class WorkPlaceType(str, Enum):
    """Work location type."""
    ONSITE = "onsite"
    REMOTE = "remote"
    HYBRID = "hybrid"


class EmploymentType(str, Enum):
    """Employment type."""
    FULLTIME = "fulltime"
    PARTTIME = "parttime"
    CONTRACT = "contract"
    INTERNSHIP = "internship"


class MatchMode(str, Enum):
    """Match analysis mode."""
    FULL = "full"           # 完整 JD 文本匹配
    URL = "url"             # 通过 URL 获取 JD
    INFER = "infer"         # 根据基本信息推断匹配


# JD Match schemas
class JDMatchRequest(BaseModel):
    """Request body for JD matching analysis."""
    resume_text: str = Field(..., description="User's resume text")
    jd_text: Optional[str] = Field(None, description="Job description text")
    jd_url: Optional[str] = Field(None, description="Job URL to fetch JD from")
    job_title: Optional[str] = Field(None, description="Job title")
    company_name: Optional[str] = Field(None, description="Company name for infer mode")
    location: Optional[str] = Field(None, description="Job location for infer mode")
    salary: Optional[str] = Field(None, description="Salary range for infer mode")
    match_mode: MatchMode = Field(MatchMode.FULL, description="Match analysis mode")
    output_language: str = Field("zh", description="Output language: 'zh' or 'en'")


class JDMatchResponse(BaseModel):
    """Response data for JD matching analysis."""
    score: int = Field(..., ge=0, le=100, description="Match score 0-100")
    level: MatchLevel = Field(..., description="Match level classification")
    summary: Optional[str] = Field(None, description="One-line summary of the match")
    highlights: List[str] = Field(default_factory=list, description="Matching strengths")
    gaps: List[str] = Field(default_factory=list, description="Missing or weak areas")
    suggestions_for_resume: List[str] = Field(default_factory=list, description="Resume improvement suggestions")
    suggestions_for_decision: str = Field("", description="Decision suggestion")


# JD Parse schemas
class JDParseRequest(BaseModel):
    """Request body for JD parsing."""
    jd_text: Optional[str] = Field(None, description="Pasted JD text")
    jd_url: Optional[str] = Field(None, description="JD URL to fetch")
    source: Optional[str] = Field(None, description="Source: 'boss_zhipin', 'linkedin', 'lagou', 'other'")


class JDParseResponse(BaseModel):
    """Response data for JD parsing."""
    job_title: Optional[str] = None
    company_name: Optional[str] = None
    location: Optional[str] = None
    salary_range: Optional[str] = None
    work_place_type: Optional[WorkPlaceType] = None
    experience_level: Optional[str] = None
    degree_requirement: Optional[str] = None
    industry: Optional[str] = None
    employment_type: Optional[EmploymentType] = None
    responsibilities: List[str] = Field(default_factory=list)
    requirements: List[str] = Field(default_factory=list)
    tags: List[str] = Field(default_factory=list)
    raw_text_cleaned: Optional[str] = None
    source_url: Optional[str] = None
    parsed_success: bool = True
