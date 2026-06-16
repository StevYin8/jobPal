"""Cloud resume library routes backed by private OSS objects."""
from __future__ import annotations

import re
import uuid
from datetime import datetime
from pathlib import PurePosixPath
from typing import Optional

from fastapi import APIRouter, Depends, File, Form, Header, HTTPException, UploadFile
from loguru import logger
from sqlalchemy.orm import Session

from app.api.dependencies import get_db
from app.api.routes.auth import verify_token
from app.config import get_settings
from app.models.user import User
from app.models.user_sync import UserResume
from app.schemas.resume_library import (
    ResumeDownloadUrlResponse,
    ResumeLibraryItemResponse,
    ResumeLibraryListResponse,
    ResumeUpdateRequest,
    ResumeUploadResponse,
)
from app.services.oss_storage import OSSConfigError, OSSObjectStorage, OSSStorageError


router = APIRouter(prefix="/resume-library", tags=["Resume Library"])

ALLOWED_EXTENSIONS = {
    ".pdf": "PDF",
    ".doc": "DOC",
    ".docx": "DOCX",
    ".txt": "TXT",
    ".md": "MD",
}
DEFAULT_CONTENT_TYPES = {
    ".pdf": "application/pdf",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    ".txt": "text/plain",
    ".md": "text/markdown",
}


def get_current_user(
    authorization: Optional[str] = Header(None),
    db: Session = Depends(get_db),
) -> User:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="请先登录")

    token = authorization.replace("Bearer ", "")
    payload = verify_token(token)
    user_id = payload.get("user_id")
    if not user_id:
        raise HTTPException(status_code=401, detail="无效的Token")

    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    return user


def _active_resume_query(db: Session, user_id: int):
    return db.query(UserResume).filter(
        UserResume.user_id == user_id,
        UserResume.is_deleted == False,  # noqa: E712
    )


def _format_file_size(size_bytes: Optional[int]) -> Optional[str]:
    if size_bytes is None:
        return None
    if size_bytes < 1024:
        return f"{size_bytes} B"
    if size_bytes < 1024 * 1024:
        return f"{size_bytes / 1024:.1f} KB"
    return f"{size_bytes / 1024 / 1024:.1f} MB"


def _safe_filename(filename: str) -> str:
    cleaned = re.sub(r"[/\\\x00-\x1f]+", "_", filename or "resume")
    cleaned = cleaned.strip(" ._")
    return cleaned[:180] or "resume"


def _extension(filename: str) -> str:
    return PurePosixPath(filename.lower()).suffix


def _resume_to_response(resume: UserResume) -> ResumeLibraryItemResponse:
    return ResumeLibraryItemResponse(
        id=resume.client_id,
        name=resume.name,
        file_name=resume.original_file_name or resume.name,
        file_type=resume.file_type,
        file_size=resume.file_size or _format_file_size(resume.file_size_bytes),
        file_size_bytes=resume.file_size_bytes,
        content_type=resume.content_type,
        is_default=bool(resume.is_default),
        has_file=bool(resume.object_key),
        storage_provider=resume.storage_provider,
        last_updated=resume.last_updated,
        created_at=resume.created_at,
        updated_at=resume.updated_at,
    )


def _get_storage() -> OSSObjectStorage:
    settings = get_settings()
    endpoint = settings.oss_internal_endpoint if settings.oss_use_internal_endpoint else settings.oss_endpoint
    return OSSObjectStorage(
        access_key_id=settings.oss_access_key_id,
        access_key_secret=settings.oss_access_key_secret,
        bucket=settings.oss_bucket,
        endpoint=endpoint,
        public_bucket_domain=settings.oss_public_bucket_domain,
        region=settings.oss_region,
    )


def _get_resume_or_404(db: Session, user_id: int, resume_id: str) -> UserResume:
    resume = _active_resume_query(db, user_id).filter(UserResume.client_id == resume_id).first()
    if not resume:
        raise HTTPException(status_code=404, detail="简历不存在")
    return resume


@router.get("", response_model=ResumeLibraryListResponse)
async def list_resumes(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    resumes = (
        _active_resume_query(db, user.id)
        .order_by(UserResume.is_default.desc(), UserResume.updated_at.desc())
        .all()
    )
    items = [_resume_to_response(resume) for resume in resumes]
    return ResumeLibraryListResponse(resumes=items, total=len(items))


@router.post("/upload", response_model=ResumeUploadResponse)
async def upload_resume(
    file: UploadFile = File(...),
    name: Optional[str] = Form(None),
    is_default: bool = Form(False),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    original_filename = _safe_filename(file.filename or "resume")
    ext = _extension(original_filename)
    if ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(status_code=400, detail="仅支持 PDF、DOC、DOCX、TXT、Markdown 简历")

    settings = get_settings()
    max_bytes = max(1, settings.resume_upload_max_mb) * 1024 * 1024
    data = await file.read()
    if not data:
        raise HTTPException(status_code=400, detail="上传文件为空")
    if len(data) > max_bytes:
        raise HTTPException(status_code=413, detail=f"简历文件不能超过 {settings.resume_upload_max_mb} MB")

    resume_id = uuid.uuid4().hex
    content_type = file.content_type or DEFAULT_CONTENT_TYPES.get(ext) or "application/octet-stream"
    object_key = f"users/{user.id}/resumes/{resume_id}/original{ext}"
    display_name = (name or PurePosixPath(original_filename).stem or "未命名简历").strip()[:255]
    now = datetime.utcnow()

    try:
        storage = _get_storage()
        storage.upload_bytes(object_key, data, content_type)
    except OSSConfigError as e:
        raise HTTPException(status_code=503, detail=f"OSS 未配置：{e}") from e
    except OSSStorageError as e:
        logger.error(f"[RESUME_LIBRARY] upload_oss_failed | user_id={user.id} | err={e}")
        raise HTTPException(status_code=502, detail="简历上传到 OSS 失败，请稍后重试") from e

    should_be_default = is_default or _active_resume_query(db, user.id).count() == 0
    if should_be_default:
        _active_resume_query(db, user.id).update({UserResume.is_default: False}, synchronize_session=False)

    resume = UserResume(
        user_id=user.id,
        client_id=resume_id,
        name=display_name,
        file_type=ALLOWED_EXTENSIONS[ext],
        file_size=_format_file_size(len(data)),
        file_size_bytes=len(data),
        original_file_name=original_filename,
        content_type=content_type,
        storage_provider="oss",
        storage_bucket=settings.oss_bucket,
        storage_region=settings.oss_region,
        storage_endpoint=settings.oss_endpoint,
        object_key=object_key,
        is_default=should_be_default,
        is_deleted=False,
        last_updated=now,
        client_created_at=now,
        client_updated_at=now,
    )
    db.add(resume)
    db.commit()
    db.refresh(resume)

    logger.info(f"[RESUME_LIBRARY] uploaded | user_id={user.id} | resume_id={resume.client_id} | bytes={len(data)}")
    return ResumeUploadResponse(resume=_resume_to_response(resume))


@router.patch("/{resume_id}", response_model=ResumeLibraryItemResponse)
async def update_resume(
    resume_id: str,
    request: ResumeUpdateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    resume = _get_resume_or_404(db, user.id, resume_id)
    now = datetime.utcnow()

    if request.name is not None:
        resume.name = request.name.strip()[:255]
    if request.is_default is not None:
        if request.is_default:
            _active_resume_query(db, user.id).update({UserResume.is_default: False}, synchronize_session=False)
            resume.is_default = True
        else:
            resume.is_default = False

    resume.last_updated = now
    resume.client_updated_at = now
    resume.updated_at = now
    db.commit()
    db.refresh(resume)
    return _resume_to_response(resume)


@router.get("/{resume_id}/download-url", response_model=ResumeDownloadUrlResponse)
async def get_resume_download_url(
    resume_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    resume = _get_resume_or_404(db, user.id, resume_id)
    if not resume.object_key:
        raise HTTPException(status_code=404, detail="这份简历没有可下载文件")

    settings = get_settings()
    try:
        storage = _get_storage()
        download_url = storage.signed_download_url(
            resume.object_key,
            expires_seconds=settings.oss_signed_url_expires_seconds,
            filename=resume.original_file_name or resume.name,
            content_type=resume.content_type,
        )
    except OSSConfigError as e:
        raise HTTPException(status_code=503, detail=f"OSS 未配置：{e}") from e

    return ResumeDownloadUrlResponse(
        download_url=download_url,
        expires_in=settings.oss_signed_url_expires_seconds,
    )


@router.delete("/{resume_id}", response_model=ResumeLibraryItemResponse)
async def delete_resume(
    resume_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    resume = _get_resume_or_404(db, user.id, resume_id)

    if resume.object_key:
        try:
            _get_storage().delete_object(resume.object_key)
        except OSSConfigError as e:
            raise HTTPException(status_code=503, detail=f"OSS 未配置：{e}") from e
        except OSSStorageError as e:
            logger.error(f"[RESUME_LIBRARY] delete_oss_failed | user_id={user.id} | resume_id={resume_id} | err={e}")
            raise HTTPException(status_code=502, detail="删除 OSS 简历文件失败，请稍后重试") from e

    deleted_response = _resume_to_response(resume)
    resume.is_deleted = True
    resume.is_default = False
    resume.client_updated_at = datetime.utcnow()
    resume.updated_at = datetime.utcnow()
    db.commit()

    next_default = _active_resume_query(db, user.id).order_by(UserResume.updated_at.desc()).first()
    if next_default:
        next_default.is_default = True
        next_default.client_updated_at = datetime.utcnow()
        db.commit()

    return deleted_response
