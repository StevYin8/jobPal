"""
Data sync routes for cloud synchronization.
Supports structured data sync for jobs, interviews, chat sessions, resumes, and MBTI results.
"""
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, Header
from sqlalchemy.orm import Session
from typing import Optional
from loguru import logger
import json

from app.api.dependencies import get_db
from app.models.user import User
from app.models.user_sync import (
    UserJob, UserInterview, UserChatSession, 
    UserResume, UserMBTIResult, SyncMetadata
)
from app.schemas.sync import (
    SyncUploadRequest, SyncUploadResponse,
    SyncDownloadResponse, SyncMetadataResponse, SyncClearResponse,
    JobSyncSchema, InterviewSyncSchema, ChatSessionSyncSchema,
    ResumeSyncSchema, MBTIResultSyncSchema, ChatMessageSchema
)
from app.services.agent.memory_service import MemoryService
from app.services.membership_policy import (
    FREE_ACTIVE_JOB_LIMIT,
    FREE_INTERVIEWS_PER_JOB_LIMIT,
    FREE_RESUME_LIMIT,
    free_limit_message,
    is_user_pro,
)

router = APIRouter(prefix="/sync", tags=["Sync"])


def get_user_from_token(authorization: str, db: Session) -> User:
    """Extract and validate user from JWT token."""
    import jwt
    from app.config import get_settings
    
    settings = get_settings()
    
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid authorization header")
    
    token = authorization.replace("Bearer ", "")
    
    try:
        payload = jwt.decode(token, settings.secret_key or "your-secret-key", algorithms=["HS256"])
        user_id = payload.get("user_id")
        if not user_id:
            raise HTTPException(status_code=401, detail="Invalid token")
        
        user = db.query(User).filter(User.id == user_id).first()
        if not user:
            raise HTTPException(status_code=404, detail="User not found")
        
        return user
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=401, detail="Token expired")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=401, detail="Invalid token")


def parse_datetime(dt_str: Optional[str]) -> Optional[datetime]:
    """Parse ISO8601 datetime string."""
    if not dt_str:
        return None
    try:
        # Handle various ISO8601 formats
        dt_str = dt_str.replace('Z', '+00:00')
        return datetime.fromisoformat(dt_str)
    except (ValueError, TypeError):
        return None


def format_datetime(dt: Optional[datetime]) -> Optional[str]:
    """Format datetime to ISO8601 string."""
    if not dt:
        return None
    return dt.isoformat()


def _job_memory_event(event_type: str, data: JobSyncSchema, source: str) -> dict:
    return {
        "event_type": event_type,
        "session_id": data.id,
        "subject_type": "user_job",
        "subject_id": data.id,
        "source": source,
        "payload": {
            "job_id": data.id,
            "title": data.position,
            "job_title": data.position,
            "company": data.companyName,
            "city": data.location,
            "salary_raw": data.salary,
            "status": data.status,
            "is_favorite": data.isFavorite,
            "is_archived": data.isArchived,
            "selected_resume_id": data.selectedResumeId,
        },
        "importance": 0.75 if data.status in {"applied", "interviewing", "offer"} else 0.45,
    }


def _interview_memory_event(event_type: str, data: InterviewSyncSchema, source: str) -> dict:
    return {
        "event_type": event_type,
        "session_id": data.id,
        "subject_type": "interview",
        "subject_id": data.id,
        "source": source,
        "payload": {
            "interview_id": data.id,
            "job_id": data.jobId,
            "company": data.companyName,
            "job_title": data.jobTitle,
            "type": data.type,
            "date": data.date,
            "status": data.status,
            "result": data.result,
            "feedback": data.feedback,
            "notes": data.notes,
        },
        "importance": 0.85 if event_type == "interview_completed" else 0.75,
    }


def _resume_memory_event(event_type: str, data: ResumeSyncSchema, source: str) -> dict:
    return {
        "event_type": event_type,
        "session_id": data.id,
        "subject_type": "resume",
        "subject_id": data.id,
        "source": source,
        "payload": {
            "resume_id": data.id,
            "resume_name": data.name,
            "file_type": data.fileType,
            "file_size": data.fileSize,
            "is_default": data.isDefault,
            "tags": data.tags,
            "detected_language": data.detectedLanguage,
        },
        "importance": 0.70 if event_type == "resume_uploaded" else 0.55,
    }


def _enforce_free_sync_limits(data: SyncUploadRequest, user: User) -> None:
    if is_user_pro(user):
        return

    active_jobs = [
        job for job in data.jobs
        if not job.isDeleted and not job.isArchived
    ]
    if len(active_jobs) > FREE_ACTIVE_JOB_LIMIT:
        raise HTTPException(
            status_code=403,
            detail=free_limit_message("active_jobs", FREE_ACTIVE_JOB_LIMIT),
        )

    interviews_by_job: dict[str, int] = {}
    for interview in data.interviews:
        if interview.isDeleted:
            continue
        interviews_by_job[interview.jobId] = interviews_by_job.get(interview.jobId, 0) + 1
    for job_data in data.jobs:
        if job_data.isDeleted:
            continue
        embedded = [interview for interview in (job_data.interviews or []) if not interview.isDeleted]
        if embedded:
            interviews_by_job[job_data.id] = max(interviews_by_job.get(job_data.id, 0), len(embedded))
    if any(count > FREE_INTERVIEWS_PER_JOB_LIMIT for count in interviews_by_job.values()):
        raise HTTPException(
            status_code=403,
            detail=free_limit_message("interviews_per_job", FREE_INTERVIEWS_PER_JOB_LIMIT),
        )

    active_resumes = [resume for resume in data.resumes if not resume.isDeleted]
    if len(active_resumes) > FREE_RESUME_LIMIT:
        raise HTTPException(
            status_code=403,
            detail=free_limit_message("resumes", FREE_RESUME_LIMIT),
        )


# ============== Upload API ==============

@router.post("/upload", response_model=SyncUploadResponse)
async def upload_sync_data(
    data: SyncUploadRequest,
    authorization: str = Header(...),
    db: Session = Depends(get_db)
):
    """
    Upload user data for cloud sync.
    Supports incremental sync - only updates changed data.
    """
    user = get_user_from_token(authorization, db)
    _enforce_free_sync_limits(data, user)
    
    try:
        stats = {
            "jobs": {"created": 0, "updated": 0},
            "interviews": {"created": 0, "updated": 0},
            "chatSessions": {"created": 0, "updated": 0},
            "resumes": {"created": 0, "updated": 0},
            "mbtiResults": {"created": 0, "updated": 0}
        }
        pending_memory_events = []
        
        # Process Jobs
        for job_data in data.jobs:
            existing = db.query(UserJob).filter(
                UserJob.user_id == user.id,
                UserJob.client_id == job_data.id
            ).first()
            
            client_updated = parse_datetime(job_data.updatedAt) or parse_datetime(job_data.createdAt)
            
            if existing:
                # Update if client data is newer
                if client_updated and (not existing.client_updated_at or client_updated > existing.client_updated_at):
                    previous_status = existing.status
                    _update_job(existing, job_data)
                    stats["jobs"]["updated"] += 1
                    if previous_status != job_data.status:
                        event_type = "job_applied" if job_data.status == "applied" else "dashboard_job_status_changed"
                        pending_memory_events.append(_job_memory_event(event_type, job_data, source="sync_job_update"))
            else:
                # Create new
                new_job = _create_job(user.id, job_data)
                db.add(new_job)
                stats["jobs"]["created"] += 1
                pending_memory_events.append(_job_memory_event("dashboard_job_created", job_data, source="sync_job_create"))
        
        # Process Interviews
        for interview_data in data.interviews:
            existing = db.query(UserInterview).filter(
                UserInterview.user_id == user.id,
                UserInterview.client_id == interview_data.id
            ).first()
            
            client_updated = parse_datetime(interview_data.updatedAt) or parse_datetime(interview_data.createdAt)
            
            if existing:
                if client_updated and (not existing.client_updated_at or client_updated > existing.client_updated_at):
                    previous_status = existing.status
                    _update_interview(existing, interview_data)
                    stats["interviews"]["updated"] += 1
                    if previous_status != interview_data.status or interview_data.feedback:
                        event_type = "interview_completed" if interview_data.status == "completed" else "interview_scheduled"
                        pending_memory_events.append(_interview_memory_event(event_type, interview_data, source="sync_interview_update"))
            else:
                new_interview = _create_interview(user.id, interview_data)
                db.add(new_interview)
                stats["interviews"]["created"] += 1
                pending_memory_events.append(_interview_memory_event("interview_scheduled", interview_data, source="sync_interview_create"))
        
        # Process Chat Sessions
        for session_data in data.chatSessions:
            existing = db.query(UserChatSession).filter(
                UserChatSession.user_id == user.id,
                UserChatSession.client_id == session_data.id
            ).first()
            
            client_updated = parse_datetime(session_data.updatedAt)
            
            if existing:
                if client_updated and (not existing.client_updated_at or client_updated > existing.client_updated_at):
                    _update_chat_session(existing, session_data)
                    stats["chatSessions"]["updated"] += 1
            else:
                new_session = _create_chat_session(user.id, session_data)
                db.add(new_session)
                stats["chatSessions"]["created"] += 1
        
        # Process Resumes
        for resume_data in data.resumes:
            existing = db.query(UserResume).filter(
                UserResume.user_id == user.id,
                UserResume.client_id == resume_data.id
            ).first()
            
            client_updated = parse_datetime(resume_data.updatedAt) or parse_datetime(resume_data.createdAt)
            
            if existing:
                if client_updated and (not existing.client_updated_at or client_updated > existing.client_updated_at):
                    _update_resume(existing, resume_data)
                    stats["resumes"]["updated"] += 1
                    pending_memory_events.append(_resume_memory_event("resume_updated", resume_data, source="sync_resume_update"))
            else:
                new_resume = _create_resume(user.id, resume_data)
                db.add(new_resume)
                stats["resumes"]["created"] += 1
                pending_memory_events.append(_resume_memory_event("resume_uploaded", resume_data, source="sync_resume_create"))

        db.flush()
        _ensure_default_resume_for_sync(db, user.id)
        
        # Process MBTI Results
        for mbti_data in data.mbtiResults:
            existing = db.query(UserMBTIResult).filter(
                UserMBTIResult.user_id == user.id,
                UserMBTIResult.client_id == mbti_data.id
            ).first()
            
            client_updated = parse_datetime(mbti_data.updatedAt) or parse_datetime(mbti_data.createdAt)
            
            if existing:
                if client_updated and (not existing.client_updated_at or client_updated > existing.client_updated_at):
                    _update_mbti_result(existing, mbti_data)
                    stats["mbtiResults"]["updated"] += 1
            else:
                new_mbti = _create_mbti_result(user.id, mbti_data)
                db.add(new_mbti)
                stats["mbtiResults"]["created"] += 1
        
        # Update sync metadata
        sync_time = datetime.utcnow()
        _update_sync_metadata(db, user.id, sync_time, is_upload=True)
        
        db.commit()

        memory_service = MemoryService(db)
        for event in pending_memory_events[:120]:
            try:
                memory_service.record_event(user, event, promote=True)
            except Exception as exc:
                logger.warning(f"Memory event recording failed for user {user.id}: {exc}")
        
        logger.info(f"Sync upload completed for user {user.id}: {stats}")
        
        return SyncUploadResponse(
            success=True,
            message="数据同步成功",
            syncTime=sync_time.isoformat(),
            stats=stats
        )
    except HTTPException:
        raise
    except Exception as e:
        db.rollback()
        logger.error(f"Sync upload error for user {user.id}: {e}")
        raise HTTPException(status_code=500, detail=f"同步失败: {str(e)}")


# ============== Download API ==============

@router.get("/download", response_model=SyncDownloadResponse)
async def download_sync_data(
    authorization: str = Header(...),
    db: Session = Depends(get_db)
):
    """
    Download user data from cloud.
    Returns all non-deleted data.
    """
    user = get_user_from_token(authorization, db)
    
    try:
        # Get all user data
        jobs = db.query(UserJob).filter(
            UserJob.user_id == user.id,
            UserJob.is_deleted == False
        ).all()
        
        interviews = db.query(UserInterview).filter(
            UserInterview.user_id == user.id,
            UserInterview.is_deleted == False
        ).all()
        
        chat_sessions = db.query(UserChatSession).filter(
            UserChatSession.user_id == user.id,
            UserChatSession.is_deleted == False
        ).all()
        
        resumes = db.query(UserResume).filter(
            UserResume.user_id == user.id,
            UserResume.is_deleted == False
        ).all()
        
        mbti_results = db.query(UserMBTIResult).filter(
            UserMBTIResult.user_id == user.id,
            UserMBTIResult.is_deleted == False
        ).all()
        
        # Convert to response schemas
        jobs_data = [_job_to_schema(job) for job in jobs]
        interviews_data = [_interview_to_schema(interview) for interview in interviews]
        chat_sessions_data = [_chat_session_to_schema(session) for session in chat_sessions]
        resumes_data = [_resume_to_schema(resume) for resume in resumes]
        mbti_results_data = [_mbti_result_to_schema(mbti) for mbti in mbti_results]
        
        # Update sync metadata
        sync_time = datetime.utcnow()
        _update_sync_metadata(db, user.id, sync_time, is_download=True)
        db.commit()
        
        logger.info(f"Sync download completed for user {user.id}: jobs={len(jobs)}, interviews={len(interviews)}, chats={len(chat_sessions)}, resumes={len(resumes)}, mbti={len(mbti_results)}")
        
        return SyncDownloadResponse(
            jobs=jobs_data,
            interviews=interviews_data,
            chatSessions=chat_sessions_data,
            resumes=resumes_data,
            mbtiResults=mbti_results_data,
            syncTime=sync_time.isoformat(),
            stats={
                "totalJobs": len(jobs),
                "totalInterviews": len(interviews),
                "totalChatSessions": len(chat_sessions),
                "totalResumes": len(resumes),
                "totalMbtiResults": len(mbti_results)
            }
        )
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Sync download error for user {user.id}: {e}")
        raise HTTPException(status_code=500, detail=f"获取同步数据失败: {str(e)}")


# ============== Metadata API ==============

@router.get("/metadata", response_model=SyncMetadataResponse)
async def get_sync_metadata(
    authorization: str = Header(...),
    db: Session = Depends(get_db)
):
    """
    Get sync metadata for the user.
    """
    user = get_user_from_token(authorization, db)
    
    try:
        metadata = db.query(SyncMetadata).filter(
            SyncMetadata.user_id == user.id
        ).first()
        
        if not metadata:
            return SyncMetadataResponse()
        
        return SyncMetadataResponse(
            lastSyncAt=format_datetime(metadata.last_sync_at),
            lastUploadAt=format_datetime(metadata.last_upload_at),
            lastDownloadAt=format_datetime(metadata.last_download_at),
            totalJobs=metadata.total_jobs or 0,
            totalInterviews=metadata.total_interviews or 0,
            totalChatSessions=metadata.total_chat_sessions or 0,
            totalResumes=metadata.total_resumes or 0,
            totalMbtiResults=metadata.total_mbti_results or 0
        )
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Get sync metadata error for user {user.id}: {e}")
        raise HTTPException(status_code=500, detail=f"获取同步元数据失败: {str(e)}")


# ============== Clear API ==============

@router.delete("/clear", response_model=SyncClearResponse)
async def clear_sync_data(
    authorization: str = Header(...),
    db: Session = Depends(get_db)
):
    """
    Clear all user sync data from cloud.
    """
    user = get_user_from_token(authorization, db)
    
    try:
        deleted_counts = {}
        
        # Delete all user data
        deleted_counts["jobs"] = db.query(UserJob).filter(UserJob.user_id == user.id).delete()
        deleted_counts["interviews"] = db.query(UserInterview).filter(UserInterview.user_id == user.id).delete()
        deleted_counts["chatSessions"] = db.query(UserChatSession).filter(UserChatSession.user_id == user.id).delete()
        deleted_counts["resumes"] = db.query(UserResume).filter(UserResume.user_id == user.id).delete()
        deleted_counts["mbtiResults"] = db.query(UserMBTIResult).filter(UserMBTIResult.user_id == user.id).delete()
        
        # Delete metadata
        db.query(SyncMetadata).filter(SyncMetadata.user_id == user.id).delete()
        
        db.commit()
        
        logger.info(f"Sync data cleared for user {user.id}: {deleted_counts}")
        
        return SyncClearResponse(
            success=True,
            message="云端数据已清除",
            deletedCounts=deleted_counts
        )
    except HTTPException:
        raise
    except Exception as e:
        db.rollback()
        logger.error(f"Sync clear error for user {user.id}: {e}")
        raise HTTPException(status_code=500, detail=f"清除数据失败: {str(e)}")


# ============== Helper Functions ==============

def _update_sync_metadata(db: Session, user_id: int, sync_time: datetime, is_upload: bool = False, is_download: bool = False):
    """Update or create sync metadata."""
    metadata = db.query(SyncMetadata).filter(SyncMetadata.user_id == user_id).first()
    
    if not metadata:
        metadata = SyncMetadata(user_id=user_id)
        db.add(metadata)
    
    metadata.last_sync_at = sync_time
    if is_upload:
        metadata.last_upload_at = sync_time
    if is_download:
        metadata.last_download_at = sync_time
    
    # Update counts
    metadata.total_jobs = db.query(UserJob).filter(UserJob.user_id == user_id, UserJob.is_deleted == False).count()
    metadata.total_interviews = db.query(UserInterview).filter(UserInterview.user_id == user_id, UserInterview.is_deleted == False).count()
    metadata.total_chat_sessions = db.query(UserChatSession).filter(UserChatSession.user_id == user_id, UserChatSession.is_deleted == False).count()
    metadata.total_resumes = db.query(UserResume).filter(UserResume.user_id == user_id, UserResume.is_deleted == False).count()
    metadata.total_mbti_results = db.query(UserMBTIResult).filter(UserMBTIResult.user_id == user_id, UserMBTIResult.is_deleted == False).count()


def _parse_resume_tags(raw_value: Optional[str]) -> list[str]:
    if not raw_value:
        return []
    try:
        value = json.loads(raw_value)
        if isinstance(value, list):
            return [str(item) for item in value if item]
    except (json.JSONDecodeError, TypeError):
        pass
    return []


def _resume_tags_for_sync(resume: UserResume) -> list[str]:
    tags = _parse_resume_tags(resume.tags_json)
    if tags:
        return tags
    tags = []
    if resume.is_default:
        tags.append("默认")
    if resume.detected_language == "en":
        tags.append("英文简历")
    elif resume.detected_language == "bilingual":
        tags.append("中英文简历")
    elif resume.detected_language == "zh":
        tags.append("中文简历")
    return tags


def _ensure_default_resume_for_sync(db: Session, user_id: int) -> None:
    resumes = (
        db.query(UserResume)
        .filter(UserResume.user_id == user_id, UserResume.is_deleted == False)  # noqa: E712
        .order_by(UserResume.is_default.desc(), UserResume.updated_at.desc())
        .all()
    )
    if not resumes or any(resume.is_default for resume in resumes):
        return
    default_resume = resumes[0]
    default_resume.is_default = True
    tags = _parse_resume_tags(default_resume.tags_json)
    if "默认" not in tags:
        tags.insert(0, "默认")
    default_resume.tags_json = json.dumps(tags, ensure_ascii=False)
    default_resume.client_updated_at = datetime.utcnow()


# Job helpers
def _create_job(user_id: int, data: JobSyncSchema) -> UserJob:
    return UserJob(
        user_id=user_id,
        client_id=data.id,
        company_name=data.companyName,
        position=data.position,
        status=data.status,
        salary=data.salary,
        location=data.location,
        description=data.description,
        notes=data.notes,
        job_url=data.jobUrl,
        description_type=data.descriptionType,
        contact_person=data.contactPerson,
        contact_email=data.contactEmail,
        contact_phone=data.contactPhone,
        is_favorite=data.isFavorite,
        is_pinned=data.isPinned,
        is_archived=data.isArchived,
        is_deleted=data.isDeleted,
        selected_resume_id=data.selectedResumeId,
        application_date=parse_datetime(data.applicationDate),
        status_updated_at=parse_datetime(data.statusUpdatedAt),
        client_created_at=parse_datetime(data.createdAt) or datetime.utcnow(),
        client_updated_at=parse_datetime(data.updatedAt) or datetime.utcnow()
    )


def _update_job(job: UserJob, data: JobSyncSchema):
    job.company_name = data.companyName
    job.position = data.position
    job.status = data.status
    job.salary = data.salary
    job.location = data.location
    job.description = data.description
    job.notes = data.notes
    job.job_url = data.jobUrl
    job.description_type = data.descriptionType
    job.contact_person = data.contactPerson
    job.contact_email = data.contactEmail
    job.contact_phone = data.contactPhone
    job.is_favorite = data.isFavorite
    job.is_pinned = data.isPinned
    job.is_archived = data.isArchived
    job.is_deleted = data.isDeleted
    job.selected_resume_id = data.selectedResumeId
    job.application_date = parse_datetime(data.applicationDate)
    job.status_updated_at = parse_datetime(data.statusUpdatedAt)
    job.client_updated_at = parse_datetime(data.updatedAt) or datetime.utcnow()


def _job_to_schema(job: UserJob) -> JobSyncSchema:
    return JobSyncSchema(
        id=job.client_id,
        companyName=job.company_name,
        position=job.position,
        status=job.status,
        salary=job.salary,
        location=job.location,
        description=job.description,
        notes=job.notes,
        jobUrl=job.job_url,
        descriptionType=job.description_type,
        contactPerson=job.contact_person,
        contactEmail=job.contact_email,
        contactPhone=job.contact_phone,
        isFavorite=job.is_favorite,
        isPinned=job.is_pinned,
        isArchived=job.is_archived,
        isDeleted=job.is_deleted,
        selectedResumeId=job.selected_resume_id,
        applicationDate=format_datetime(job.application_date),
        statusUpdatedAt=format_datetime(job.status_updated_at),
        createdAt=format_datetime(job.client_created_at) or "",
        updatedAt=format_datetime(job.client_updated_at),
        interviews=[]
    )


# Interview helpers
def _create_interview(user_id: int, data: InterviewSyncSchema) -> UserInterview:
    return UserInterview(
        user_id=user_id,
        client_id=data.id,
        job_client_id=data.jobId,
        company_name=data.companyName,
        job_title=data.jobTitle,
        interview_type=data.type,
        custom_type_name=data.customTypeName,
        interview_date=parse_datetime(data.date) or datetime.utcnow(),
        start_time=data.startTime,
        end_time=data.endTime,
        location=data.location,
        notes=data.notes,
        status=data.status,
        result=data.result,
        feedback=data.feedback,
        is_added_to_calendar=data.isAddedToCalendar,
        is_deleted=data.isDeleted,
        client_created_at=parse_datetime(data.createdAt) or datetime.utcnow(),
        client_updated_at=parse_datetime(data.updatedAt) or datetime.utcnow()
    )


def _update_interview(interview: UserInterview, data: InterviewSyncSchema):
    interview.job_client_id = data.jobId
    interview.company_name = data.companyName
    interview.job_title = data.jobTitle
    interview.interview_type = data.type
    interview.custom_type_name = data.customTypeName
    interview.interview_date = parse_datetime(data.date) or interview.interview_date
    interview.start_time = data.startTime
    interview.end_time = data.endTime
    interview.location = data.location
    interview.notes = data.notes
    interview.status = data.status
    interview.result = data.result
    interview.feedback = data.feedback
    interview.is_added_to_calendar = data.isAddedToCalendar
    interview.is_deleted = data.isDeleted
    interview.client_updated_at = parse_datetime(data.updatedAt) or datetime.utcnow()


def _interview_to_schema(interview: UserInterview) -> InterviewSyncSchema:
    return InterviewSyncSchema(
        id=interview.client_id,
        jobId=interview.job_client_id,
        companyName=interview.company_name,
        jobTitle=interview.job_title,
        type=interview.interview_type,
        customTypeName=interview.custom_type_name,
        date=format_datetime(interview.interview_date) or "",
        startTime=interview.start_time,
        endTime=interview.end_time,
        location=interview.location,
        notes=interview.notes,
        status=interview.status,
        result=interview.result,
        feedback=interview.feedback,
        isAddedToCalendar=interview.is_added_to_calendar,
        isDeleted=interview.is_deleted,
        createdAt=format_datetime(interview.client_created_at),
        updatedAt=format_datetime(interview.client_updated_at)
    )


# Chat Session helpers
def _create_chat_session(user_id: int, data: ChatSessionSyncSchema) -> UserChatSession:
    messages_json = json.dumps([msg.model_dump() for msg in data.messages], ensure_ascii=False) if data.messages else None
    return UserChatSession(
        user_id=user_id,
        client_id=data.id,
        title=data.title,
        persona_type=data.personaType,
        messages_json=messages_json,
        is_deleted=data.isDeleted,
        client_created_at=parse_datetime(data.createdAt) or datetime.utcnow(),
        client_updated_at=parse_datetime(data.updatedAt) or datetime.utcnow()
    )


def _update_chat_session(session: UserChatSession, data: ChatSessionSyncSchema):
    session.title = data.title
    session.persona_type = data.personaType
    session.messages_json = json.dumps([msg.model_dump() for msg in data.messages], ensure_ascii=False) if data.messages else None
    session.is_deleted = data.isDeleted
    session.client_updated_at = parse_datetime(data.updatedAt) or datetime.utcnow()


def _chat_session_to_schema(session: UserChatSession) -> ChatSessionSyncSchema:
    messages = []
    if session.messages_json:
        try:
            messages_data = json.loads(session.messages_json)
            messages = [ChatMessageSchema(**msg) for msg in messages_data]
        except (json.JSONDecodeError, TypeError):
            pass
    
    return ChatSessionSyncSchema(
        id=session.client_id,
        title=session.title,
        personaType=session.persona_type,
        messages=messages,
        isDeleted=session.is_deleted,
        createdAt=format_datetime(session.client_created_at) or "",
        updatedAt=format_datetime(session.client_updated_at) or ""
    )


# Resume helpers
def _create_resume(user_id: int, data: ResumeSyncSchema) -> UserResume:
    tags = _normalize_resume_tags_for_write(data.tags, data.isDefault)
    return UserResume(
        user_id=user_id,
        client_id=data.id,
        name=data.name,
        file_type=data.fileType,
        file_size=data.fileSize,
        is_default=data.isDefault,
        tags_json=json.dumps(tags, ensure_ascii=False) if tags else None,
        detected_language=data.detectedLanguage,
        is_deleted=data.isDeleted,
        last_updated=parse_datetime(data.lastUpdated),
        client_created_at=parse_datetime(data.createdAt) or datetime.utcnow(),
        client_updated_at=parse_datetime(data.updatedAt) or datetime.utcnow()
    )


def _update_resume(resume: UserResume, data: ResumeSyncSchema):
    tags = _normalize_resume_tags_for_write(data.tags or _parse_resume_tags(resume.tags_json), data.isDefault)
    resume.name = data.name
    resume.file_type = data.fileType
    resume.file_size = data.fileSize
    resume.is_default = data.isDefault
    resume.tags_json = json.dumps(tags, ensure_ascii=False) if tags else None
    resume.detected_language = data.detectedLanguage or resume.detected_language
    resume.is_deleted = data.isDeleted
    resume.last_updated = parse_datetime(data.lastUpdated)
    resume.client_updated_at = parse_datetime(data.updatedAt) or datetime.utcnow()


def _resume_to_schema(resume: UserResume) -> ResumeSyncSchema:
    return ResumeSyncSchema(
        id=resume.client_id,
        name=resume.name,
        fileType=resume.file_type,
        fileSize=resume.file_size,
        isDefault=resume.is_default,
        tags=_resume_tags_for_sync(resume),
        detectedLanguage=resume.detected_language,
        isDeleted=resume.is_deleted,
        lastUpdated=format_datetime(resume.last_updated),
        createdAt=format_datetime(resume.client_created_at),
        updatedAt=format_datetime(resume.client_updated_at)
    )


def _normalize_resume_tags_for_write(tags: list[str], is_default: bool) -> list[str]:
    next_tags = [str(tag) for tag in tags if tag]
    next_tags = [tag for tag in next_tags if tag != "默认"]
    if is_default:
        next_tags.insert(0, "默认")
    return list(dict.fromkeys(next_tags))


# MBTI Result helpers
def _create_mbti_result(user_id: int, data: MBTIResultSyncSchema) -> UserMBTIResult:
    return UserMBTIResult(
        user_id=user_id,
        client_id=data.id,
        mbti_type=data.type,
        e_score=data.eScore,
        i_score=data.iScore,
        s_score=data.sScore,
        n_score=data.nScore,
        t_score=data.tScore,
        f_score=data.fScore,
        j_score=data.jScore,
        p_score=data.pScore,
        is_deleted=data.isDeleted,
        test_date=parse_datetime(data.testDate) or datetime.utcnow(),
        client_created_at=parse_datetime(data.createdAt) or datetime.utcnow(),
        client_updated_at=parse_datetime(data.updatedAt) or datetime.utcnow()
    )


def _update_mbti_result(mbti: UserMBTIResult, data: MBTIResultSyncSchema):
    mbti.mbti_type = data.type
    mbti.e_score = data.eScore
    mbti.i_score = data.iScore
    mbti.s_score = data.sScore
    mbti.n_score = data.nScore
    mbti.t_score = data.tScore
    mbti.f_score = data.fScore
    mbti.j_score = data.jScore
    mbti.p_score = data.pScore
    mbti.is_deleted = data.isDeleted
    mbti.test_date = parse_datetime(data.testDate) or mbti.test_date
    mbti.client_updated_at = parse_datetime(data.updatedAt) or datetime.utcnow()


def _mbti_result_to_schema(mbti: UserMBTIResult) -> MBTIResultSyncSchema:
    return MBTIResultSyncSchema(
        id=mbti.client_id,
        type=mbti.mbti_type,
        eScore=mbti.e_score,
        iScore=mbti.i_score,
        sScore=mbti.s_score,
        nScore=mbti.n_score,
        tScore=mbti.t_score,
        fScore=mbti.f_score,
        jScore=mbti.j_score,
        pScore=mbti.p_score,
        isDeleted=mbti.is_deleted,
        testDate=format_datetime(mbti.test_date) or "",
        createdAt=format_datetime(mbti.client_created_at),
        updatedAt=format_datetime(mbti.client_updated_at)
    )
