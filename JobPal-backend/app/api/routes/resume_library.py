"""Cloud resume library routes backed by private OSS objects."""
from __future__ import annotations

import re
import uuid
from datetime import datetime
from pathlib import PurePosixPath
from time import perf_counter
from typing import Optional
from urllib.parse import urlencode

from fastapi import APIRouter, Depends, File, Form, Header, HTTPException, Query, Request, UploadFile
from fastapi.responses import FileResponse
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
from app.services.oss_storage import LocalObjectStorage, OSSConfigError, OSSObjectStorage, OSSStorageError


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

    return _user_from_token(db, authorization.replace("Bearer ", ""))


def _user_from_token(db: Session, token: str) -> User:
    payload = verify_token(token)
    user_id = payload.get("user_id")
    if not user_id:
        raise HTTPException(status_code=401, detail="无效的Token")

    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    return user


def _get_current_user_from_header_or_query(
    authorization: Optional[str],
    token: Optional[str],
    db: Session,
) -> User:
    if authorization and authorization.startswith("Bearer "):
        return _user_from_token(db, authorization.replace("Bearer ", ""))
    if token:
        return _user_from_token(db, token)
    raise HTTPException(status_code=401, detail="请先登录")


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


def _get_storage() -> OSSObjectStorage | LocalObjectStorage:
    settings = get_settings()
    provider = settings.resume_storage_provider.strip().lower()
    if provider == "local":
        return LocalObjectStorage(root_dir=settings.resume_local_storage_dir)
    if provider != "oss":
        raise OSSConfigError(f"不支持的简历存储后端：{settings.resume_storage_provider}")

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
    request: Request,
    file: UploadFile = File(...),
    name: Optional[str] = Form(None),
    is_default: bool = Form(False),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    started_at = perf_counter()
    original_filename = _safe_filename(file.filename or "resume")
    ext = _extension(original_filename)
    upload_context = {
        "request_id": request.headers.get("x-request-id") or "",
        "user_id": user.id,
        "filename": original_filename,
        "ext": ext or "<none>",
        "content_type": file.content_type or "",
    }
    logger.info("[RESUME_LIBRARY] upload_received | {}", upload_context)
    if ext not in ALLOWED_EXTENSIONS:
        logger.warning("[RESUME_LIBRARY] upload_rejected_type | {}", upload_context)
        raise HTTPException(status_code=400, detail="仅支持 PDF、DOC、DOCX、TXT、Markdown 简历")

    settings = get_settings()
    max_bytes = max(1, settings.resume_upload_max_mb) * 1024 * 1024
    data = await file.read()
    upload_context["bytes"] = len(data)
    upload_context["max_bytes"] = max_bytes
    logger.info("[RESUME_LIBRARY] file_read_completed | {}", upload_context)
    if not data:
        logger.warning("[RESUME_LIBRARY] upload_rejected_empty | {}", upload_context)
        raise HTTPException(status_code=400, detail="上传文件为空")
    if len(data) > max_bytes:
        logger.warning("[RESUME_LIBRARY] upload_rejected_too_large | max_bytes={} | {}", max_bytes, upload_context)
        raise HTTPException(status_code=413, detail=f"简历文件不能超过 {settings.resume_upload_max_mb} MB")

    resume_id = uuid.uuid4().hex
    content_type = file.content_type or DEFAULT_CONTENT_TYPES.get(ext) or "application/octet-stream"
    object_key = f"users/{user.id}/resumes/{resume_id}/original{ext}"
    display_name = (name or PurePosixPath(original_filename).stem or "未命名简历").strip()[:255]
    now = datetime.utcnow()

    try:
        storage = _get_storage()
        upload_context["storage_provider"] = settings.resume_storage_provider.strip().lower()
        upload_context["object_key"] = object_key
        upload_context["resume_id"] = resume_id
        logger.info("[RESUME_LIBRARY] storage_upload_start | {}", upload_context)
        storage.upload_bytes(object_key, data, content_type)
        upload_context["storage_elapsed_ms"] = round((perf_counter() - started_at) * 1000, 1)
        logger.info("[RESUME_LIBRARY] storage_upload_completed | {}", upload_context)
    except OSSConfigError as e:
        logger.error("[RESUME_LIBRARY] storage_config_error | {} | err={}", upload_context, e)
        raise HTTPException(status_code=503, detail=f"OSS 未配置：{e}") from e
    except OSSStorageError as e:
        logger.error("[RESUME_LIBRARY] storage_upload_failed | {} | err={}", upload_context, e)
        raise HTTPException(status_code=502, detail="简历上传到 OSS 失败，请稍后重试") from e

    should_be_default = is_default or _active_resume_query(db, user.id).count() == 0
    upload_context["is_default"] = should_be_default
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
        storage_provider=settings.resume_storage_provider.strip().lower(),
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
    logger.info("[RESUME_LIBRARY] db_save_start | {}", upload_context)
    db.commit()
    db.refresh(resume)
    upload_context["total_elapsed_ms"] = round((perf_counter() - started_at) * 1000, 1)

    logger.info(
        "[RESUME_LIBRARY] upload_completed | request_id={} | user_id={} | resume_id={} | storage_provider={} | object_key={} | bytes={} | default={} | elapsed_ms={}",
        upload_context["request_id"],
        user.id,
        resume.client_id,
        resume.storage_provider,
        object_key,
        len(data),
        should_be_default,
        upload_context["total_elapsed_ms"],
    )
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
    request: Request,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    resume = _get_resume_or_404(db, user.id, resume_id)
    if not resume.object_key:
        raise HTTPException(status_code=404, detail="这份简历没有可下载文件")

    settings = get_settings()
    if resume.storage_provider == "local":
        auth_header = request.headers.get("authorization", "")
        download_token = auth_header.replace("Bearer ", "", 1) if auth_header.startswith("Bearer ") else ""
        query = f"?{urlencode({'token': download_token})}" if download_token else ""
        download_url = f"{request.url_for('download_resume_file', resume_id=resume_id)}{query}"
        logger.info(
            "[RESUME_LIBRARY] local_download_url_created | user_id={} | resume_id={} | object_key={}",
            user.id,
            resume_id,
            resume.object_key,
        )
        return ResumeDownloadUrlResponse(download_url=download_url, expires_in=settings.oss_signed_url_expires_seconds)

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


@router.get("/{resume_id}/download-file", name="download_resume_file")
async def download_resume_file(
    resume_id: str,
    authorization: Optional[str] = Header(None),
    token: Optional[str] = Query(None),
    db: Session = Depends(get_db),
):
    user = _get_current_user_from_header_or_query(authorization, token, db)
    resume = _get_resume_or_404(db, user.id, resume_id)
    if not resume.object_key:
        raise HTTPException(status_code=404, detail="这份简历没有可下载文件")
    if resume.storage_provider != "local":
        raise HTTPException(status_code=400, detail="这份简历需要使用下载链接")

    try:
        storage = _get_storage()
        if not isinstance(storage, LocalObjectStorage):
            raise OSSConfigError("当前服务未启用本地简历存储")
        path = storage.local_file_path(resume.object_key)
    except OSSConfigError as e:
        raise HTTPException(status_code=503, detail=f"本地简历存储未配置：{e}") from e
    except OSSStorageError as e:
        logger.error(
            "[RESUME_LIBRARY] local_download_failed | user_id={} | resume_id={} | object_key={} | err={}",
            user.id,
            resume_id,
            resume.object_key,
            e,
        )
        raise HTTPException(status_code=404, detail="简历文件不存在，请重新上传") from e

    logger.info(
        "[RESUME_LIBRARY] local_download_started | user_id={} | resume_id={} | object_key={}",
        user.id,
        resume_id,
        resume.object_key,
    )
    return FileResponse(
        path,
        media_type=resume.content_type or "application/octet-stream",
        filename=resume.original_file_name or resume.name,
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
