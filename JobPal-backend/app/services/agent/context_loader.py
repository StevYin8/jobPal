"""Context loading for jojo agent."""
from typing import Any, Dict

from loguru import logger
from sqlalchemy import desc
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.job import Job
from app.models.saved_job import SavedJob
from app.models.user import User
from app.models.user_sync import UserInterview, UserJob, UserResume
from app.schemas.chat import ChatRequest
from app.services.oss_storage import LocalObjectStorage, OSSConfigError, OSSObjectStorage, OSSStorageError
from app.services.agent.utils import safe_json_loads, truncate
from app.services.resume_profile_sync import extract_resume_text


class AgentContextLoader:
    def __init__(self, db: Session):
        self.db = db
        self._storage = None

    def _get_resume_storage(self):
        if self._storage is not None:
            return self._storage
        settings = get_settings()
        provider = settings.resume_storage_provider.strip().lower()
        if provider == "local":
            self._storage = LocalObjectStorage(root_dir=settings.resume_local_storage_dir)
            return self._storage
        if provider != "oss":
            raise OSSConfigError(f"不支持的简历存储后端：{settings.resume_storage_provider}")

        endpoint = settings.oss_internal_endpoint if settings.oss_use_internal_endpoint else settings.oss_endpoint
        self._storage = OSSObjectStorage(
            access_key_id=settings.oss_access_key_id,
            access_key_secret=settings.oss_access_key_secret,
            bucket=settings.oss_bucket,
            endpoint=endpoint,
            public_bucket_domain=settings.oss_public_bucket_domain,
            region=settings.oss_region,
        )
        return self._storage

    def _read_resume_text(self, user: User, resume: UserResume) -> str:
        if not resume.object_key:
            return ""
        try:
            data = self._get_resume_storage().download_bytes(resume.object_key)
            return extract_resume_text(
                data,
                resume.original_file_name or resume.name,
                resume.content_type or "",
            )
        except (OSSConfigError, OSSStorageError) as exc:
            logger.warning(
                "[JOJO_CONTEXT] resume_text_read_failed | user_id={} | resume_id={} | err={}",
                user.id,
                resume.client_id,
                exc,
            )
        except Exception as exc:
            logger.warning(
                "[JOJO_CONTEXT] resume_text_extract_failed | user_id={} | resume_id={} | err={}",
                user.id,
                resume.client_id,
                exc,
            )
        return ""

    def _merge_resume_library_context(self, resume_library: Dict[str, Any], resumes: list[Dict[str, Any]]) -> Dict[str, Any]:
        if not isinstance(resume_library, dict):
            resume_library = {}
        merged = []
        seen = set()
        for item in resumes:
            key = item.get("id") or item.get("client_id") or item.get("name")
            if key:
                seen.add(str(key))
            merged.append(item)
        legacy_resumes = resume_library.get("resumes") if isinstance(resume_library.get("resumes"), list) else []
        for item in legacy_resumes:
            if not isinstance(item, dict):
                continue
            key = item.get("id") or item.get("client_id") or item.get("name")
            if key and str(key) in seen:
                continue
            merged.append(item)
        return {**resume_library, "resumes": merged}

    def load(self, user: User, request: ChatRequest) -> Dict[str, Any]:
        context_summary = safe_json_loads(request.context_summary, {})
        account_profile = safe_json_loads(user.career_profile_data, {})
        resume_library = safe_json_loads(user.resume_library_data, {})
        job_intention = safe_json_loads(user.job_intention_detail, {})

        user_jobs = (
            self.db.query(UserJob)
            .filter(UserJob.user_id == user.id, UserJob.is_deleted == False)
            .order_by(desc(UserJob.client_updated_at))
            .limit(12)
            .all()
        )
        interviews = (
            self.db.query(UserInterview)
            .filter(UserInterview.user_id == user.id, UserInterview.is_deleted == False)
            .order_by(desc(UserInterview.interview_date))
            .limit(8)
            .all()
        )
        resumes = (
            self.db.query(UserResume)
            .filter(UserResume.user_id == user.id, UserResume.is_deleted == False)
            .order_by(desc(UserResume.is_default), desc(UserResume.last_updated))
            .limit(6)
            .all()
        )
        selected_resume_ids = {
            item.selected_resume_id
            for item in user_jobs
            if item.selected_resume_id
        }
        resume_ids_with_text = {
            item.client_id
            for item in resumes
            if item.is_default or item.client_id in selected_resume_ids
        }
        if resumes and not resume_ids_with_text:
            resume_ids_with_text.add(resumes[0].client_id)
        for item in resumes:
            if len(resume_ids_with_text) >= 2:
                break
            resume_ids_with_text.add(item.client_id)

        resume_contexts = []
        for item in resumes:
            resume_text = self._read_resume_text(user, item) if item.client_id in resume_ids_with_text else ""
            resume_contexts.append({
                "id": item.client_id,
                "client_id": item.client_id,
                "name": item.name,
                "file_name": item.original_file_name,
                "file_type": item.file_type,
                "content_type": item.content_type,
                "is_default": item.is_default,
                "last_updated": item.last_updated.isoformat() if item.last_updated else None,
                "has_file": bool(item.object_key),
                "has_content": bool(resume_text),
                "content": truncate(resume_text, 9000),
            })

        saved = (
            self.db.query(SavedJob, Job)
            .join(Job, SavedJob.job_id == Job.id)
            .filter(SavedJob.user_id == user.id)
            .order_by(desc(SavedJob.created_at))
            .limit(10)
            .all()
        )

        return {
            "context_summary": context_summary,
            "account_profile": account_profile,
            "resume_library": self._merge_resume_library_context(resume_library, resume_contexts),
            "job_intention": job_intention,
            "user_jobs": [
                {
                    "company": item.company_name,
                    "position": item.position,
                    "status": item.status,
                    "salary": item.salary,
                    "location": item.location,
                    "description": truncate(item.description, 900),
                    "selected_resume_id": item.selected_resume_id,
                }
                for item in user_jobs
            ],
            "interviews": [
                {
                    "company": item.company_name,
                    "position": item.job_title,
                    "type": item.interview_type,
                    "custom_type_name": item.custom_type_name,
                    "date": item.interview_date.isoformat() if item.interview_date else None,
                    "status": item.status,
                    "location": truncate(item.location, 300),
                    "notes": truncate(item.notes, 600),
                    "feedback": truncate(item.feedback, 600),
                }
                for item in interviews
            ],
            "resumes": resume_contexts,
            "saved_jobs": [
                {
                    "id": job.id,
                    "title": job.title,
                    "company": job.company,
                    "city": job.city,
                    "salary": job.salary_raw,
                    "skills": job.skills or [],
                    "tags": job.tags or [],
                }
                for _saved, job in saved
            ],
        }
