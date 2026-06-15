"""Context loading for jojo agent."""
from typing import Any, Dict

from sqlalchemy import desc
from sqlalchemy.orm import Session

from app.models.job import Job
from app.models.saved_job import SavedJob
from app.models.user import User
from app.models.user_sync import UserInterview, UserJob, UserResume
from app.schemas.chat import ChatRequest
from app.services.agent.utils import safe_json_loads, truncate


class AgentContextLoader:
    def __init__(self, db: Session):
        self.db = db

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
            "resume_library": resume_library,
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
                    "date": item.interview_date.isoformat() if item.interview_date else None,
                    "status": item.status,
                    "feedback": truncate(item.feedback, 600),
                }
                for item in interviews
            ],
            "resumes": [
                {
                    "id": item.client_id,
                    "name": item.name,
                    "file_type": item.file_type,
                    "is_default": item.is_default,
                    "last_updated": item.last_updated.isoformat() if item.last_updated else None,
                }
                for item in resumes
            ],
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

