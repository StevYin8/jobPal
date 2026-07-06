"""Career user model aggregation for personalized jojo."""
from collections import Counter
from datetime import datetime, timedelta
from typing import Any, Dict, List, Set

from sqlalchemy import desc
from sqlalchemy.orm import Session

from app.models.agent import AgentFeedback
from app.models.saved_job import SavedJob
from app.models.user import User
from app.models.user_sync import UserInterview, UserJob, UserResume
from app.services.agent.memory_service import MemoryService
from app.services.agent.utils import extract_keywords, listify, safe_json_loads


NEGATIVE_REASON_LABELS = {
    "irrelevant": "不相关",
    "salary_low": "薪资偏低",
    "location_bad": "地点不合适",
    "too_junior": "太初级",
    "too_senior": "太高级",
    "outsourcing": "不想看外包/派遣",
    "company_bad": "公司不合适",
}


class CareerUserModelService:
    """Builds a compact, explainable model of the user's current job search."""

    def __init__(self, db: Session):
        self.db = db
        self.memory_service = MemoryService(db)

    def build(self, user: User) -> Dict[str, Any]:
        profile = safe_json_loads(user.career_profile_data, {})
        intention = safe_json_loads(user.job_intention_detail, {})
        resume_library = safe_json_loads(user.resume_library_data, {})
        memories = self.memory_service.list_user_memories(user)
        jobs = (
            self.db.query(UserJob)
            .filter(UserJob.user_id == user.id, UserJob.is_deleted == False)
            .order_by(desc(UserJob.client_updated_at))
            .limit(80)
            .all()
        )
        interviews = (
            self.db.query(UserInterview)
            .filter(UserInterview.user_id == user.id, UserInterview.is_deleted == False)
            .order_by(desc(UserInterview.interview_date))
            .limit(30)
            .all()
        )
        resumes = (
            self.db.query(UserResume)
            .filter(UserResume.user_id == user.id, UserResume.is_deleted == False)
            .order_by(desc(UserResume.is_default), desc(UserResume.last_updated))
            .limit(12)
            .all()
        )
        saved_count = self.db.query(SavedJob).filter(SavedJob.user_id == user.id).count()
        feedback_rows = (
            self.db.query(AgentFeedback)
            .filter(AgentFeedback.user_id == user.id)
            .order_by(desc(AgentFeedback.created_at))
            .limit(120)
            .all()
        )

        target_roles = self._target_roles(user, profile, intention, memories, jobs)
        cities = self._target_cities(profile, intention, memories, jobs)
        skills = self._skills(profile, resume_library, memories, jobs)
        negative_preferences = self._negative_preferences(memories, feedback_rows)
        stage = self._stage(jobs, interviews)
        workflow_state = self._workflow_state(jobs, interviews, resumes, target_roles)
        career_portrait = self.memory_service._active_career_portrait(user) or {}
        target_roles = self._dedupe_short(target_roles + listify(career_portrait.get("target_roles")), limit=8)
        cities = self._dedupe_short(cities + listify(career_portrait.get("target_cities")), limit=6)
        for signal in (career_portrait.get("negative_constraints") or career_portrait.get("negative_signals") or []):
            negative_preferences.append({
                "source": "career_portrait",
                "reason": "portrait_negative_signal",
                "label": str(signal)[:120],
            })
        portrait_stage = career_portrait.get("current_stage") or career_portrait.get("stage")
        if portrait_stage and stage == "exploring":
            stage = portrait_stage

        return {
            "user_id": user.id,
            "updated_at": datetime.utcnow().isoformat(),
            "stage": stage,
            "workflow_state": workflow_state,
            "target_roles": target_roles,
            "target_cities": cities,
            "salary": {
                "min": intention.get("salary_min") or intention.get("salaryMin"),
                "max": intention.get("salary_max") or intention.get("salaryMax"),
            },
            "work_type": intention.get("work_type") or intention.get("workType"),
            "skills": skills,
            "negative_preferences": negative_preferences,
            "positive_signals": self._positive_signals(memories, jobs, saved_count),
            "feedback_summary": self._feedback_summary(feedback_rows),
            "career_portrait": career_portrait,
            "activity": {
                "tracked_jobs": len(jobs),
                "saved_jobs": saved_count,
                "active_interviews": sum(1 for item in interviews if item.status != "completed"),
                "resumes": len(resumes),
            },
            "memories": [m for m in memories if m.get("status", "active") == "active"][:20],
        }

    def _target_roles(self, user: User, profile: Dict[str, Any], intention: Dict[str, Any], memories: List[Dict[str, Any]], jobs: List[UserJob]) -> List[str]:
        candidates = []
        for value in [
            intention.get("position"),
            intention.get("target_position"),
            user.job_intention,
            profile.get("headline"),
        ]:
            if value:
                candidates.append(str(value))
        for memory in memories:
            if (memory.get("memory_type") or memory.get("type")) in {"goal", "target_job", "explicit"}:
                candidates.extend(extract_keywords(str(memory.get("value") or ""), limit=6))
        for job in jobs[:20]:
            if job.position:
                candidates.append(job.position)
        return self._dedupe_short(candidates, limit=8)

    def _target_cities(self, profile: Dict[str, Any], intention: Dict[str, Any], memories: List[Dict[str, Any]], jobs: List[UserJob]) -> List[str]:
        cities = []
        cities.extend(listify(intention.get("work_cities") or intention.get("cities")))
        if profile.get("location"):
            cities.append(profile["location"])
        for memory in memories:
            text = str(memory.get("value") or "")
            for city in ["北京", "上海", "深圳", "广州", "杭州", "成都", "武汉", "南京", "苏州", "远程"]:
                if city in text:
                    cities.append(city)
        for job in jobs[:20]:
            if job.location:
                cities.append(job.location)
        return self._dedupe_short(cities, limit=6)

    def _skills(self, profile: Dict[str, Any], resume_library: Dict[str, Any], memories: List[Dict[str, Any]], jobs: List[UserJob]) -> List[str]:
        skills = []
        for item in listify(profile.get("skills")):
            if isinstance(item, str):
                skills.append(item)
        for resume in resume_library.get("resumes") or []:
            if isinstance(resume, dict):
                skills.extend(extract_keywords(" ".join(str(resume.get(k) or "") for k in ("content", "text", "resume_text", "summary")), limit=14))
        for memory in memories:
            if (memory.get("memory_type") or memory.get("type")) in {"skill", "profile", "conversation_summary"}:
                skills.extend(extract_keywords(str(memory.get("value") or ""), limit=8))
        for job in jobs[:20]:
            skills.extend(extract_keywords(f"{job.position} {job.description or ''}", limit=8))
        return self._dedupe_short(skills, limit=24)

    def _negative_preferences(self, memories: List[Dict[str, Any]], feedback_rows: List[AgentFeedback]) -> List[Dict[str, Any]]:
        result = []
        for memory in memories:
            text = str(memory.get("value") or "")
            if any(word in text for word in ["不要", "不想", "别再", "不推荐", "排除"]):
                result.append({
                    "source": "memory",
                    "reason": memory.get("key") or "preference",
                    "label": text[:120],
                })
        for reason, count in Counter(row.reason for row in feedback_rows if row.reason).most_common(8):
            result.append({
                "source": "feedback",
                "reason": reason,
                "label": NEGATIVE_REASON_LABELS.get(reason, reason),
                "count": count,
            })
        return result[:12]

    def _positive_signals(self, memories: List[Dict[str, Any]], jobs: List[UserJob], saved_count: int) -> Dict[str, Any]:
        statuses = Counter(job.status for job in jobs if job.status)
        return {
            "saved_jobs_count": saved_count,
            "tracked_statuses": dict(statuses),
            "explicit_goals": [
                memory.get("value")
                for memory in memories
                if (memory.get("memory_type") or memory.get("type")) in {"goal", "explicit"}
            ][:5],
        }

    def _feedback_summary(self, feedback_rows: List[AgentFeedback]) -> Dict[str, Any]:
        by_event = Counter(row.event_type for row in feedback_rows)
        by_reason = Counter(row.reason for row in feedback_rows if row.reason)
        recent_cutoff = datetime.utcnow() - timedelta(days=14)
        recent_negative_job_ids: Set[int] = {
            int(row.job_id)
            for row in feedback_rows
            if row.job_id and row.event_type in {"not_interested", "irrelevant"} and row.created_at and row.created_at.replace(tzinfo=None) >= recent_cutoff
        }
        return {
            "events": dict(by_event),
            "reasons": dict(by_reason),
            "recent_negative_job_ids": list(recent_negative_job_ids),
        }

    def _stage(self, jobs: List[UserJob], interviews: List[UserInterview]) -> str:
        statuses = Counter(job.status for job in jobs if job.status)
        if statuses.get("offered") or statuses.get("accepted"):
            return "offer_compare"
        if statuses.get("interviewing") or any(item.status == "scheduled" for item in interviews):
            return "interviewing"
        if statuses.get("applied"):
            return "active_applying"
        if jobs:
            return "shortlisting"
        return "exploring"

    def _workflow_state(
        self,
        jobs: List[UserJob],
        interviews: List[UserInterview],
        resumes: List[UserResume],
        target_roles: List[str],
    ) -> Dict[str, Any]:
        """Return the explicit Jojo workflow state used by agent planning.

        `stage` stays backward-compatible for existing clients. This field is
        the stricter state machine Jojo uses to know where the user is stuck.
        """
        active_jobs = [job for job in jobs if not getattr(job, "is_archived", False)]
        statuses = Counter(job.status for job in active_jobs if job.status)
        active_interviews = [
            interview
            for interview in interviews
            if interview.status in {"scheduled", "rescheduled"}
        ]
        pending_written = [interview for interview in active_interviews if self._is_written_assessment(interview)]
        pending_interviews = [interview for interview in active_interviews if interview not in pending_written]
        readable_resume_count = sum(1 for resume in resumes if not getattr(resume, "is_deleted", False))

        if pending_written:
            state = "written_test_pending"
            label = "待笔试"
            reason = "检测到待完成的笔试/OA/测评记录。"
        elif pending_interviews or statuses.get("interviewing"):
            state = "interview_pending"
            label = "待面试"
            reason = "检测到待面试记录或投递状态已进入面试。"
        elif statuses.get("applied") or statuses.get("offered") or statuses.get("accepted") or statuses.get("rejected"):
            state = "applied"
            label = "已投递"
            reason = "已有投递或投递结果记录。"
        elif readable_resume_count:
            state = "resume_uploaded"
            label = "已上传简历"
            reason = "已有可用简历记录，下一步应做目标岗位匹配。"
        elif target_roles:
            state = "direction_confirmed"
            label = "已定方向"
            reason = "已识别目标岗位方向，但还没有可用简历。"
        else:
            state = "unpositioned"
            label = "未定位"
            reason = "还缺目标岗位方向。"

        return {
            "state": state,
            "label": label,
            "reason": reason,
            "counts": {
                "target_roles": len(target_roles),
                "resumes": readable_resume_count,
                "applications": sum(statuses.get(status, 0) for status in {"applied", "interviewing", "offered", "accepted", "rejected"}),
                "pending_written_tests": len(pending_written),
                "pending_interviews": len(pending_interviews),
            },
            "next_gate": self._workflow_next_gate(state),
        }

    def _is_written_assessment(self, interview: UserInterview) -> bool:
        text = " ".join(
            str(value or "")
            for value in [
                interview.interview_type,
                interview.custom_type_name,
                interview.notes,
                interview.location,
            ]
        ).lower()
        return any(term in text for term in ["笔试", "测评", "在线测试", "机试", "oa", "written", "assessment", "coding test"])

    def _workflow_next_gate(self, state: str) -> str:
        gates = {
            "unpositioned": "confirm_target_role",
            "direction_confirmed": "upload_or_parse_resume",
            "resume_uploaded": "match_resume_to_jobs",
            "applied": "follow_up_or_prepare_assessment",
            "written_test_pending": "prepare_written_assessment",
            "interview_pending": "prepare_interview",
        }
        return gates.get(state, "review_progress")

    def _dedupe_short(self, values: List[Any], limit: int) -> List[str]:
        seen = set()
        result = []
        for value in values:
            text = str(value or "").strip()
            if not text or text.lower() in seen:
                continue
            seen.add(text.lower())
            result.append(text[:80])
            if len(result) >= limit:
                break
        return result
