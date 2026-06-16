"""
Pydantic schemas for data synchronization API.
"""
from datetime import datetime
from typing import Optional, List, Any
from pydantic import BaseModel, Field


# ============== Job Schemas ==============

class JobSyncSchema(BaseModel):
    """Job data for sync."""
    id: str = Field(..., description="客户端UUID")
    companyName: str = Field(..., description="公司名称")
    position: str = Field(..., description="职位名称")
    status: str = Field(default="wishlist", description="状态")
    salary: Optional[str] = None
    location: Optional[str] = None
    description: Optional[str] = None
    notes: Optional[str] = None
    jobUrl: Optional[str] = None
    descriptionType: Optional[str] = "text"
    contactPerson: Optional[str] = None
    contactEmail: Optional[str] = None
    contactPhone: Optional[str] = None
    isFavorite: bool = False
    isPinned: bool = False
    isArchived: bool = False
    isDeleted: bool = False
    selectedResumeId: Optional[str] = None
    applicationDate: Optional[str] = None
    statusUpdatedAt: Optional[str] = None
    createdAt: str = Field(..., description="创建时间 ISO8601")
    updatedAt: Optional[str] = None
    
    # 面试数据内嵌
    interviews: List["InterviewSyncSchema"] = []

    class Config:
        from_attributes = True


# ============== Interview Schemas ==============

class InterviewSyncSchema(BaseModel):
    """Interview data for sync."""
    id: str = Field(..., description="客户端UUID")
    jobId: str = Field(..., description="关联的Job UUID")
    companyName: str = Field(..., description="公司名称")
    jobTitle: Optional[str] = None
    type: str = Field(..., description="面试类型")
    customTypeName: Optional[str] = None
    date: str = Field(..., description="面试日期 ISO8601")
    startTime: Optional[str] = None
    endTime: Optional[str] = None
    location: Optional[str] = None
    notes: Optional[str] = None
    status: str = "scheduled"
    result: Optional[str] = "none"
    feedback: Optional[str] = None
    isAddedToCalendar: bool = False
    isDeleted: bool = False
    createdAt: Optional[str] = None
    updatedAt: Optional[str] = None

    class Config:
        from_attributes = True


# ============== Chat Session Schemas ==============

class ChatMessageSchema(BaseModel):
    """Chat message for sync."""
    id: str
    role: str
    content: str
    timestamp: str
    sceneType: Optional[str] = None


class ChatSessionSyncSchema(BaseModel):
    """Chat session data for sync."""
    id: str = Field(..., description="客户端UUID")
    title: Optional[str] = None
    personaType: Optional[str] = "bestie_big_sis"
    messages: List[ChatMessageSchema] = []
    isDeleted: bool = False
    createdAt: str
    updatedAt: str

    class Config:
        from_attributes = True


# ============== Resume Schemas ==============

class ResumeSyncSchema(BaseModel):
    """Resume data for sync (metadata only, no file content)."""
    id: str = Field(..., description="客户端UUID")
    name: str = Field(..., description="简历名称")
    fileType: Optional[str] = None
    fileSize: Optional[str] = None
    isDefault: bool = False
    tags: List[str] = []
    detectedLanguage: Optional[str] = None
    isDeleted: bool = False
    lastUpdated: Optional[str] = None
    createdAt: Optional[str] = None
    updatedAt: Optional[str] = None

    class Config:
        from_attributes = True


# ============== MBTI Schemas ==============

class MBTIResultSyncSchema(BaseModel):
    """MBTI result data for sync."""
    id: str = Field(..., description="客户端UUID")
    type: str = Field(..., description="MBTI类型，如INTJ")
    eScore: int = 0
    iScore: int = 0
    sScore: int = 0
    nScore: int = 0
    tScore: int = 0
    fScore: int = 0
    jScore: int = 0
    pScore: int = 0
    isDeleted: bool = False
    testDate: str = Field(..., description="测试日期 ISO8601")
    createdAt: Optional[str] = None
    updatedAt: Optional[str] = None

    class Config:
        from_attributes = True


# ============== Sync Request/Response ==============

class SyncUploadRequest(BaseModel):
    """Request body for uploading sync data."""
    jobs: List[JobSyncSchema] = []
    interviews: List[InterviewSyncSchema] = []
    chatSessions: List[ChatSessionSyncSchema] = []
    resumes: List[ResumeSyncSchema] = []
    mbtiResults: List[MBTIResultSyncSchema] = []
    # 客户端最后同步时间，用于增量同步
    lastSyncTime: Optional[str] = None
    # 是否全量同步（会删除云端多余数据）
    fullSync: bool = False


class SyncUploadResponse(BaseModel):
    """Response for sync upload."""
    success: bool
    message: str
    syncTime: str
    stats: dict = Field(default_factory=dict)


class SyncDownloadResponse(BaseModel):
    """Response for sync download."""
    jobs: List[JobSyncSchema] = []
    interviews: List[InterviewSyncSchema] = []
    chatSessions: List[ChatSessionSyncSchema] = []
    resumes: List[ResumeSyncSchema] = []
    mbtiResults: List[MBTIResultSyncSchema] = []
    syncTime: str
    stats: dict = Field(default_factory=dict)


class SyncMetadataResponse(BaseModel):
    """Response for sync metadata."""
    lastSyncAt: Optional[str] = None
    lastUploadAt: Optional[str] = None
    lastDownloadAt: Optional[str] = None
    totalJobs: int = 0
    totalInterviews: int = 0
    totalChatSessions: int = 0
    totalResumes: int = 0
    totalMbtiResults: int = 0


class SyncClearResponse(BaseModel):
    """Response for clearing sync data."""
    success: bool
    message: str
    deletedCounts: dict = Field(default_factory=dict)


# Update forward references
JobSyncSchema.model_rebuild()
