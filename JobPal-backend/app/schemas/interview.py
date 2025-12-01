"""
Interview parsing request/response schemas.
"""
from typing import Optional
from pydantic import BaseModel, Field
from enum import Enum


class InterviewType(str, Enum):
    """Interview format type."""
    ONLINE = "online"
    ONSITE = "onsite"
    PHONE = "phone"


class InterviewParseRequest(BaseModel):
    """Request body for interview information parsing."""
    raw_text: str = Field(..., description="Full text of interview notification (email, chat, calendar, etc.)")
    related_job_title: Optional[str] = Field(None, description="Related job title for context")
    related_company_name: Optional[str] = Field(None, description="Related company name for context")
    output_language: str = Field("zh", description="Output language: 'zh' or 'en'")


class InterviewParseResponse(BaseModel):
    """Response data for interview parsing."""
    company_name: Optional[str] = None
    job_title: Optional[str] = None
    round: Optional[str] = None  # Text version: '一面', 'HR 面', '技术二面'
    round_number: Optional[int] = None  # Numeric version
    interview_type: Optional[InterviewType] = None
    start_time: Optional[str] = None  # ISO 8601 format
    end_time: Optional[str] = None  # ISO 8601 format
    timezone: Optional[str] = None  # e.g., 'Asia/Shanghai'
    location: Optional[str] = None  # Physical address if onsite
    meeting_link: Optional[str] = None  # Video call link if online
    contact_person: Optional[str] = None
    contact_email: Optional[str] = None
    contact_phone: Optional[str] = None
    notes: Optional[str] = None  # Additional notes
    parsed_success: bool = True
