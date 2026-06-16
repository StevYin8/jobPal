"""
User data sync models for cloud synchronization.
These tables store user's job tracking data synced from mobile apps.
"""
from datetime import datetime
from sqlalchemy import (
    Column, BigInteger, Integer, String, DateTime, Text,
    Boolean, Index, ForeignKey, Float
)
from sqlalchemy.sql import func
from app.database import Base


class UserJob(Base):
    """
    User's job tracking records.
    Maps to iOS Job model.
    """
    __tablename__ = "user_jobs"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    
    # Job UUID from client (for cross-device sync)
    client_id = Column(String(64), nullable=False, index=True, comment="客户端UUID")
    
    # Core job info
    company_name = Column(String(255), nullable=False, comment="公司名称")
    position = Column(String(255), nullable=False, comment="职位名称")
    status = Column(String(50), nullable=False, default="wishlist", comment="状态: wishlist, applied, interviewing, offered, rejected, accepted, withdrawn")
    salary = Column(String(100), nullable=True, comment="薪资")
    location = Column(String(255), nullable=True, comment="工作地点")
    
    # Details
    description = Column(Text, nullable=True, comment="职位描述")
    notes = Column(Text, nullable=True, comment="备注")
    job_url = Column(String(1024), nullable=True, comment="职位链接")
    description_type = Column(String(20), nullable=True, default="text", comment="描述类型: text, images")
    
    # Contact info
    contact_person = Column(String(100), nullable=True, comment="联系人")
    contact_email = Column(String(255), nullable=True, comment="联系邮箱")
    contact_phone = Column(String(50), nullable=True, comment="联系电话")
    
    # Flags
    is_favorite = Column(Boolean, default=False, comment="是否收藏")
    is_pinned = Column(Boolean, default=False, comment="是否置顶")
    is_archived = Column(Boolean, default=False, comment="是否归档")
    is_deleted = Column(Boolean, default=False, comment="软删除标记")
    
    # Relations
    selected_resume_id = Column(String(64), nullable=True, comment="选中的简历ID")
    
    # Timestamps
    application_date = Column(DateTime, nullable=True, comment="投递日期")
    status_updated_at = Column(DateTime, nullable=True, comment="状态更新时间")
    client_created_at = Column(DateTime, nullable=False, comment="客户端创建时间")
    client_updated_at = Column(DateTime, nullable=False, comment="客户端更新时间")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_user_jobs_user_client", "user_id", "client_id", unique=True),
        Index("idx_user_jobs_user_status", "user_id", "status"),
    )

    def __repr__(self):
        return f"<UserJob(id={self.id}, company={self.company_name}, position={self.position})>"


class UserInterview(Base):
    """
    User's interview records.
    Maps to iOS Interview model.
    """
    __tablename__ = "user_interviews"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    
    # Client IDs for sync
    client_id = Column(String(64), nullable=False, index=True, comment="客户端UUID")
    job_client_id = Column(String(64), nullable=False, comment="关联的Job客户端UUID")
    
    # Interview info
    company_name = Column(String(255), nullable=False, comment="公司名称")
    job_title = Column(String(255), nullable=True, comment="职位名称")
    interview_type = Column(String(50), nullable=False, comment="类型: phone, video, onsite, ability, culture")
    custom_type_name = Column(String(100), nullable=True, comment="自定义类型名称")
    
    # Time
    interview_date = Column(DateTime, nullable=False, comment="面试日期")
    start_time = Column(String(20), nullable=True, comment="开始时间 HH:mm")
    end_time = Column(String(20), nullable=True, comment="结束时间 HH:mm")
    
    # Details
    location = Column(String(500), nullable=True, comment="面试地点")
    notes = Column(Text, nullable=True, comment="备注")
    
    # Status
    status = Column(String(50), nullable=False, default="scheduled", comment="状态: scheduled, completed, canceled, rescheduled")
    result = Column(String(50), nullable=True, default="none", comment="结果: none, pending, success, failure")
    feedback = Column(Text, nullable=True, comment="面试反馈")
    
    # Flags
    is_added_to_calendar = Column(Boolean, default=False, comment="是否已添加到日历")
    is_deleted = Column(Boolean, default=False, comment="软删除标记")
    
    # Timestamps
    client_created_at = Column(DateTime, nullable=False, comment="客户端创建时间")
    client_updated_at = Column(DateTime, nullable=False, comment="客户端更新时间")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_user_interviews_user_client", "user_id", "client_id", unique=True),
        Index("idx_user_interviews_job", "user_id", "job_client_id"),
    )

    def __repr__(self):
        return f"<UserInterview(id={self.id}, company={self.company_name}, type={self.interview_type})>"


class UserChatSession(Base):
    """
    User's AI chat sessions.
    Maps to iOS ChatSession model.
    """
    __tablename__ = "user_chat_sessions"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    
    # Client ID for sync
    client_id = Column(String(64), nullable=False, index=True, comment="客户端UUID")
    
    # Session info
    title = Column(String(255), nullable=True, comment="会话标题")
    persona_type = Column(String(50), nullable=True, default="bestie_big_sis", comment="AI人格类型")
    
    # Messages stored as JSON
    messages_json = Column(Text, nullable=True, comment="消息列表JSON")
    
    # Flags
    is_deleted = Column(Boolean, default=False, comment="软删除标记")
    
    # Timestamps
    client_created_at = Column(DateTime, nullable=False, comment="客户端创建时间")
    client_updated_at = Column(DateTime, nullable=False, comment="客户端更新时间")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_user_chat_sessions_user_client", "user_id", "client_id", unique=True),
    )

    def __repr__(self):
        return f"<UserChatSession(id={self.id}, title={self.title})>"


class UserResume(Base):
    """
    User's resume records.
    Maps to iOS Resume model.
    Note: File content is not synced, only metadata.
    """
    __tablename__ = "user_resumes"

    id = Column(BigInteger().with_variant(Integer, "sqlite"), primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    
    # Client ID for sync
    client_id = Column(String(64), nullable=False, index=True, comment="客户端UUID")
    
    # Resume info
    name = Column(String(255), nullable=False, comment="简历名称")
    file_type = Column(String(20), nullable=True, comment="文件类型: PDF, DOCX等")
    file_size = Column(String(50), nullable=True, comment="文件大小")
    file_size_bytes = Column(BigInteger, nullable=True, comment="文件大小（字节）")
    original_file_name = Column(String(255), nullable=True, comment="原始文件名")
    content_type = Column(String(120), nullable=True, comment="MIME类型")
    content_sha256 = Column(String(64), nullable=True, comment="文件内容SHA256")
    storage_provider = Column(String(30), nullable=True, comment="存储提供方: oss")
    storage_bucket = Column(String(255), nullable=True, comment="对象存储Bucket")
    storage_region = Column(String(80), nullable=True, comment="对象存储地域")
    storage_endpoint = Column(String(255), nullable=True, comment="对象存储Endpoint")
    object_key = Column(String(1024), nullable=True, comment="对象存储Key")
    detected_language = Column(String(20), nullable=True, comment="识别语言: zh, en, bilingual")
    tags_json = Column(Text, nullable=True, comment="简历标签JSON")
    profile_synced_at = Column(DateTime, nullable=True, comment="同步到职业档案时间")
    
    # Flags
    is_default = Column(Boolean, default=False, comment="是否默认简历")
    is_deleted = Column(Boolean, default=False, comment="软删除标记")
    
    # Timestamps
    last_updated = Column(DateTime, nullable=True, comment="简历最后更新时间")
    client_created_at = Column(DateTime, nullable=False, comment="客户端创建时间")
    client_updated_at = Column(DateTime, nullable=False, comment="客户端更新时间")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_user_resumes_user_client", "user_id", "client_id", unique=True),
    )

    def __repr__(self):
        return f"<UserResume(id={self.id}, name={self.name})>"


class UserMBTIResult(Base):
    """
    User's MBTI test results.
    Maps to iOS MBTIResult model.
    """
    __tablename__ = "user_mbti_results"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, index=True)
    
    # Client ID for sync
    client_id = Column(String(64), nullable=False, index=True, comment="客户端UUID")
    
    # MBTI result
    mbti_type = Column(String(10), nullable=False, comment="MBTI类型，如INTJ")
    
    # Scores
    e_score = Column(Integer, default=0, comment="外向分数")
    i_score = Column(Integer, default=0, comment="内向分数")
    s_score = Column(Integer, default=0, comment="感觉分数")
    n_score = Column(Integer, default=0, comment="直觉分数")
    t_score = Column(Integer, default=0, comment="思考分数")
    f_score = Column(Integer, default=0, comment="情感分数")
    j_score = Column(Integer, default=0, comment="判断分数")
    p_score = Column(Integer, default=0, comment="知觉分数")
    
    # Flags
    is_deleted = Column(Boolean, default=False, comment="软删除标记")
    
    # Timestamps
    test_date = Column(DateTime, nullable=False, comment="测试日期")
    client_created_at = Column(DateTime, nullable=False, comment="客户端创建时间")
    client_updated_at = Column(DateTime, nullable=False, comment="客户端更新时间")
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    __table_args__ = (
        Index("idx_user_mbti_results_user_client", "user_id", "client_id", unique=True),
    )

    def __repr__(self):
        return f"<UserMBTIResult(id={self.id}, type={self.mbti_type})>"


class SyncMetadata(Base):
    """
    Sync metadata for tracking sync state.
    """
    __tablename__ = "sync_metadata"

    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, ForeignKey("users.id"), nullable=False, unique=True, index=True)
    
    # Sync timestamps
    last_sync_at = Column(DateTime, nullable=True, comment="最后同步时间")
    last_upload_at = Column(DateTime, nullable=True, comment="最后上传时间")
    last_download_at = Column(DateTime, nullable=True, comment="最后下载时间")
    
    # Sync stats
    total_jobs = Column(Integer, default=0, comment="同步的职位总数")
    total_interviews = Column(Integer, default=0, comment="同步的面试总数")
    total_chat_sessions = Column(Integer, default=0, comment="同步的聊天会话总数")
    total_resumes = Column(Integer, default=0, comment="同步的简历总数")
    total_mbti_results = Column(Integer, default=0, comment="同步的MBTI结果总数")
    
    # Timestamps
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)

    def __repr__(self):
        return f"<SyncMetadata(user_id={self.user_id}, last_sync={self.last_sync_at})>"
