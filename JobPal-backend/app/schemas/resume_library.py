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
    content_sha256: Optional[str] = None
    is_default: bool = False
    tags: List[str] = Field(default_factory=list)
    detected_language: Optional[str] = None
    has_file: bool = False
    storage_provider: Optional[str] = None
    profile_synced_at: Optional[datetime] = None
    last_updated: Optional[datetime] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None


class ResumeLibraryListResponse(BaseModel):
    resumes: List[ResumeLibraryItemResponse] = Field(default_factory=list)
    total: int = 0


class ResumeUploadResponse(BaseModel):
    resume: ResumeLibraryItemResponse
    is_duplicate: bool = False
    message: Optional[str] = None


class ResumeProfileSyncResponse(BaseModel):
    resume: ResumeLibraryItemResponse
    profile: dict
    changed: bool = False
    message: Optional[str] = None


class ResumeUpdateRequest(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=255)
    is_default: Optional[bool] = None


class ResumeDownloadUrlResponse(BaseModel):
    download_url: str
    expires_in: int
