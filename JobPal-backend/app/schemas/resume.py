"""
Resume optimization request/response schemas.
"""
from typing import List, Optional
from pydantic import BaseModel, Field


class ResumeOptimizeRequest(BaseModel):
    """Request body for resume optimization."""
    resume_text: str = Field(..., description="User's existing resume text (plain text or markdown)")
    target_job_title: Optional[str] = Field(None, description="Target job title")
    target_jd_text: Optional[str] = Field(None, description="Complete JD text for targeted optimization")
    language: str = Field("zh", description="Output language: 'zh' or 'en'")
    tone: str = Field("professional", description="Tone: 'professional', 'casual', etc.")
    sections: Optional[List[str]] = Field(
        None, 
        description="Sections to optimize/generate: 'summary', 'projects', 'skills', etc."
    )


class ProjectItem(BaseModel):
    """Project item in optimized resume."""
    title: str
    content: str


class OptimizedResume(BaseModel):
    """Optimized resume content."""
    summary: Optional[str] = Field(None, description="Optimized personal summary")
    projects: Optional[List[ProjectItem]] = Field(None, description="Optimized project descriptions")
    skills: Optional[List[str]] = Field(None, description="Skill list")
    raw_markdown: str = Field(..., description="Complete markdown version of the resume")


class ResumeOptimizeResponse(BaseModel):
    """Response data for resume optimization."""
    optimized_resume: OptimizedResume
