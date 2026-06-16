"""Schemas for cloud resume library management."""
from datetime import datetime
from typing import List, Optional

from pydantic import BaseModel, Field


class ResumeLibraryItemResponse(BaseModel):
    id: str
    name: str
    file_name: Optional[str] = None
    file_type: Optional[str] = None
    file_size: Optional[str] = None
    file_size_bytes: Optional[int] = None
    content_type: Optional[str] = None
    is_default: bool = False
    has_file: bool = False
    storage_provider: Optional[str] = None
    last_updated: Optional[datetime] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None


class ResumeLibraryListResponse(BaseModel):
    resumes: List[ResumeLibraryItemResponse] = Field(default_factory=list)
    total: int = 0


class ResumeUploadResponse(BaseModel):
    resume: ResumeLibraryItemResponse


class ResumeUpdateRequest(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=255)
    is_default: Optional[bool] = None


class ResumeDownloadUrlResponse(BaseModel):
    download_url: str
    expires_in: int
