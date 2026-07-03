"""Cloud resume library routes backed by private OSS objects."""
from __future__ import annotations

import re
import uuid
import json
import hashlib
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
    ResumeProfileSyncResponse,
    ResumeUpdateRequest,
    ResumeUploadResponse,
)
from app.services.oss_storage import LocalObjectStorage, OSSConfigError, OSSObjectStorage, OSSStorageError
from app.services.membership_policy import FREE_RESUME_LIMIT, free_limit_message, is_user_pro
from app.services.resume_profile_sync import (
    build_resume_tags,
    detect_resume_language,
    extract_resume_text,
    overwrite_career_profile_from_resume,
    sync_career_profile_from_resume,
)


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
    tags = _resume_tags(resume)
    return ResumeLibraryItemResponse(
        id=resume.client_id,
        name=resume.name,
        file_name=resume.original_file_name or resume.name,
        file_type=resume.file_type,
        file_size=resume.file_size or _format_file_size(resume.file_size_bytes),
        file_size_bytes=resume.file_size_bytes,
        content_type=resume.content_type,
        content_sha256=resume.content_sha256,
        is_default=bool(resume.is_default),
        tags=tags,
        detected_language=resume.detected_language,
        has_file=bool(resume.object_key),
        storage_provider=resume.storage_provider,
        profile_synced_at=resume.profile_synced_at,
        last_updated=resume.last_updated,
        created_at=resume.created_at,
        updated_at=resume.updated_at,
    )


def _resume_tags(resume: UserResume) -> list[str]:
    if resume.tags_json:
        try:
            tags = json.loads(resume.tags_json)
            if isinstance(tags, list):
                return [str(tag) for tag in tags if tag]
        except (json.JSONDecodeError, TypeError):
            pass
    return build_resume_tags(bool(resume.is_default), resume.detected_language)


def _set_resume_tags(resume: UserResume) -> None:
    resume.tags_json = json.dumps(build_resume_tags(bool(resume.is_default), resume.detected_language), ensure_ascii=False)


def _ensure_one_default_resume(db: Session, user_id: int) -> None:
    resumes = _active_resume_query(db, user_id).order_by(UserResume.is_default.desc(), UserResume.updated_at.desc()).all()
    if not resumes or any(resume.is_default for resume in resumes):
        return

    resumes[0].is_default = True
    resumes[0].client_updated_at = datetime.utcnow()
    resumes[0].updated_at = datetime.utcnow()
    _set_resume_tags(resumes[0])
    db.flush()


def _sync_profile_from_resume_object_if_needed(user: User, resume: UserResume) -> bool:
    if not resume.object_key or resume.profile_synced_at:
        return False

    try:
        storage = _get_storage()
        data = storage.download_bytes(resume.object_key)
        resume_text = extract_resume_text(data, resume.original_file_name or resume.name, resume.content_type or "")
        language = detect_resume_language(resume_text, resume.original_file_name or resume.name) if resume_text else detect_resume_language("", resume.original_file_name or resume.name)
        resume.detected_language = language if language != "unknown" else resume.detected_language
        _set_resume_tags(resume)
        resume.profile_synced_at = datetime.utcnow()
        if not resume_text:
            return True

        sync_career_profile_from_resume(user, resume, resume_text)
        return True
    except (OSSConfigError, OSSStorageError) as exc:
        logger.warning(
            "[RESUME_LIBRARY] profile_sync_object_read_failed | user_id={} | resume_id={} | err={}",
            user.id,
            resume.client_id,
            exc,
        )
    except Exception as exc:
        logger.warning(
            "[RESUME_LIBRARY] profile_sync_object_failed | user_id={} | resume_id={} | err={}",
            user.id,
            resume.client_id,
            exc,
        )
    return False


def _extract_text_from_resume_object(user: User, resume: UserResume) -> str:
    if not resume.object_key:
        raise HTTPException(status_code=404, detail="这份简历没有可解析的原文件")

    try:
        storage = _get_storage()
        data = storage.download_bytes(resume.object_key)
        resume_text = extract_resume_text(data, resume.original_file_name or resume.name, resume.content_type or "")
    except (OSSConfigError, OSSStorageError) as exc:
        logger.warning(
            "[RESUME_LIBRARY] profile_resync_object_read_failed | user_id={} | resume_id={} | err={}",
            user.id,
            resume.client_id,
            exc,
        )
        raise HTTPException(status_code=502, detail="读取简历文件失败，请稍后重试") from exc

    language = detect_resume_language(resume_text, resume.original_file_name or resume.name) if resume_text else detect_resume_language("", resume.original_file_name or resume.name)
    resume.detected_language = language if language != "unknown" else resume.detected_language
    _set_resume_tags(resume)

    if not resume_text:
        raise HTTPException(status_code=422, detail="这份简历暂时无法提取文本，请上传可复制文本的 PDF、DOCX 或 TXT")
    return resume_text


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
    _ensure_one_default_resume(db, user.id)
    resumes = (
        _active_resume_query(db, user.id)
        .order_by(UserResume.is_default.desc(), UserResume.updated_at.desc())
        .all()
    )
    default_resume = next((resume for resume in resumes if resume.is_default), None)
    if default_resume and _sync_profile_from_resume_object_if_needed(user, default_resume):
        db.commit()
        db.refresh(default_resume)
    else:
        db.commit()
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

    content_sha256 = hashlib.sha256(data).hexdigest()
    upload_context["content_sha256"] = content_sha256[:12]
    duplicate_resume = (
        _active_resume_query(db, user.id)
        .filter(UserResume.content_sha256 == content_sha256)
        .order_by(UserResume.is_default.desc(), UserResume.updated_at.desc())
        .first()
    )
    duplicate_hash_backfilled = False
    if not duplicate_resume:
        duplicate_resume = (
            _active_resume_query(db, user.id)
            .filter(
                UserResume.original_file_name == original_filename,
                UserResume.file_size_bytes == len(data),
            )
            .order_by(UserResume.is_default.desc(), UserResume.updated_at.desc())
            .first()
        )
        if duplicate_resume and not duplicate_resume.content_sha256:
            duplicate_resume.content_sha256 = content_sha256
            duplicate_hash_backfilled = True

    if duplicate_resume:
        changed = _sync_profile_from_resume_object_if_needed(user, duplicate_resume)
        if changed or duplicate_hash_backfilled:
            duplicate_resume.content_sha256 = content_sha256
            duplicate_resume.client_updated_at = datetime.utcnow()
            duplicate_resume.updated_at = datetime.utcnow()
            db.commit()
            db.refresh(duplicate_resume)
        logger.info(
            "[RESUME_LIBRARY] upload_duplicate | request_id={} | user_id={} | existing_resume_id={} | filename={} | bytes={}",
            upload_context["request_id"],
            user.id,
            duplicate_resume.client_id,
            original_filename,
            len(data),
        )
        return ResumeUploadResponse(
            resume=_resume_to_response(duplicate_resume),
            is_duplicate=True,
            message="这份简历已经上传过了",
        )

    if not is_user_pro(user) and _active_resume_query(db, user.id).count() >= FREE_RESUME_LIMIT:
        logger.info(
            "[RESUME_LIBRARY] upload_rejected_free_limit | user_id={} | limit={}",
            user.id,
            FREE_RESUME_LIMIT,
        )
        raise HTTPException(status_code=403, detail=free_limit_message("resumes", FREE_RESUME_LIMIT))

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
        content_sha256=content_sha256,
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

    resume_text = extract_resume_text(data, original_filename, content_type)
    detected_language = detect_resume_language(resume_text, original_filename) if resume_text else detect_resume_language("", original_filename)
    resume.detected_language = detected_language if detected_language != "unknown" else None
    _set_resume_tags(resume)
    if resume_text:
        resume.profile_synced_at = now
        try:
            changed, _ = sync_career_profile_from_resume(user, resume, resume_text)
            upload_context["career_profile_synced"] = True
            upload_context["career_profile_changed"] = changed
        except Exception as exc:
            resume.profile_synced_at = None
            logger.warning("[RESUME_LIBRARY] profile_sync_failed | {} | err={}", upload_context, exc)
            upload_context["career_profile_synced"] = False
    else:
        upload_context["career_profile_synced"] = False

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
    return ResumeUploadResponse(resume=_resume_to_response(resume), is_duplicate=False, message="简历已上传")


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
            previous_defaults = _active_resume_query(db, user.id).filter(UserResume.is_default == True).all()  # noqa: E712
            for previous in previous_defaults:
                previous.is_default = False
                _set_resume_tags(previous)
            resume.is_default = True
        else:
            resume.is_default = False

    _set_resume_tags(resume)
    if resume.is_default:
        _sync_profile_from_resume_object_if_needed(user, resume)
    resume.last_updated = now
    resume.client_updated_at = now
    resume.updated_at = now
    db.commit()
    db.refresh(resume)
    return _resume_to_response(resume)


@router.post("/{resume_id}/sync-profile", response_model=ResumeProfileSyncResponse)
async def resync_resume_profile(
    resume_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    resume = _get_resume_or_404(db, user.id, resume_id)
    resume_text = _extract_text_from_resume_object(user, resume)

    try:
        changed, profile = overwrite_career_profile_from_resume(user, resume, resume_text)
        _set_resume_tags(resume)
        db.commit()
        db.refresh(resume)
    except HTTPException:
        raise
    except Exception as exc:
        db.rollback()
        logger.warning(
            "[RESUME_LIBRARY] profile_resync_failed | user_id={} | resume_id={} | err={}",
            user.id,
            resume.client_id,
            exc,
        )
        raise HTTPException(status_code=500, detail="重新解析职业档案失败，请稍后重试") from exc

    return ResumeProfileSyncResponse(
        resume=_resume_to_response(resume),
        profile=profile.model_dump(mode="json"),
        changed=changed,
        message="职业档案已根据这份简历重新解析并覆盖",
    )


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
    _set_resume_tags(resume)
    resume.client_updated_at = datetime.utcnow()
    resume.updated_at = datetime.utcnow()
    db.commit()

    next_default = _active_resume_query(db, user.id).order_by(UserResume.updated_at.desc()).first()
    if next_default:
        next_default.is_default = True
        _set_resume_tags(next_default)
        next_default.client_updated_at = datetime.utcnow()
        db.commit()

    return deleted_response
