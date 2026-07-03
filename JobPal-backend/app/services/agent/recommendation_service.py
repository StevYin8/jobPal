"""Personalized job recommendation service for jojo."""
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional
from uuid import uuid4

from sqlalchemy import desc, or_
from sqlalchemy.orm import Session

from app.models.agent import AgentFeedback, AgentTask
from app.models.job import Job
from app.models.user import User
from app.services.agent.job_intelligence_service import JobIntelligenceService
from app.services.agent.user_model_service import CareerUserModelService, NEGATIVE_REASON_LABELS
from app.services.agent.utils import extract_keywords
from app.services.job_ranking_service import job_ranking_service


class RecommendationService:
    def __init__(self, db: Session):
        self.db = db
        self.user_model_service = CareerUserModelService(db)
        self.intelligence_service = JobIntelligenceService(db)

    def recommend_jobs(self, user: User, limit: int = 12, refresh_tasks: bool = True) -> Dict[str, Any]:
        user_model = self.user_model_service.build(user)
        excluded_ids = set(user_model.get("feedback_summary", {}).get("recent_negative_job_ids") or [])
        intention = self._ranking_intention(user_model)
        keyword = self._primary_keyword(user_model)
        city = (user_model.get("target_cities") or [None])[0]

        result = job_ranking_service.search_and_rank(
            db=self.db,
            keyword=keyword,
            user_intention=intention,
            city=city,
            days=90,
            page=1,
            page_size=max(limit * 3, 30),
            exclude_ids=list(excluded_ids),
        )
        items = result.get("items") or []
        jobs = self._load_jobs([item["id"] for item in items])
        if len(jobs) < limit:
            jobs.extend(self._fallback_jobs(excluded_ids, limit=max(limit * 2, 20)))

        recommendations = []
        seen = set()
        for job in jobs:
            if not job or job.id in seen or job.id in excluded_ids:
                continue
            seen.add(job.id)
            intelligence = self.intelligence_service.get_or_create(job)
            self.intelligence_service.get_or_create_embedding(job)
            fit = self.intelligence_service.score_fit(user_model, job, intelligence)
            base_match = next((item for item in items if item.get("id") == job.id), {})
            base_score = float(base_match.get("match_score") or 50)
            final_score = round(min(100, fit["personalized_score"] * 0.72 + base_score * 0.28), 1)
            recommendations.append({
                "job": self._job_to_card(job),
                "score": final_score,
                "reasons": fit["reasons"],
                "risks": fit["risks"],
                "next_actions": fit["next_actions"],
                "skill_overlap": fit["skill_overlap"],
                "skill_gaps": fit["skill_gaps"],
                "intelligence": intelligence,
                "ranking": {
                    "base_match_score": base_match.get("match_score"),
                    "base_match_reasons": base_match.get("match_reasons") or [],
                },
            })

        recommendations.sort(key=lambda item: item["score"], reverse=True)
        recommendations = recommendations[:limit]
        tasks = self.ensure_tasks(user, user_model, recommendations) if refresh_tasks else self.list_tasks(user)
        return {
            "user_model": user_model,
            "recommendations": recommendations,
            "tasks": tasks,
            "generated_at": datetime.utcnow().isoformat(),
        }

    def record_feedback(
        self,
        user: User,
        event_type: str,
        job_id: Optional[int] = None,
        reason: Optional[str] = None,
        note: Optional[str] = None,
        context: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        feedback = AgentFeedback(
            user_id=user.id,
            job_id=job_id,
            event_type=event_type,
            reason=reason,
            note=note,
            context_json=context or {},
        )
        self.db.add(feedback)
        self.db.commit()
        self.db.refresh(feedback)

        task = None
        if event_type in {"not_interested", "irrelevant"} and reason:
            task = self._memory_hint_task(user, reason)

        return {
            "feedback": {
                "id": feedback.id,
                "job_id": feedback.job_id,
                "event_type": feedback.event_type,
                "reason": feedback.reason,
                "created_at": feedback.created_at.isoformat() if feedback.created_at else None,
            },
            "suggested_task": task,
        }

    def ensure_tasks(self, user: User, user_model: Dict[str, Any], recommendations: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        open_tasks = [
            task for task in self.list_tasks(user)
            if task.get("source") != "jojo_career_planning_engine"
        ]
        if open_tasks:
            return open_tasks[:8]

        now = datetime.utcnow()
        tasks = []
        stage = user_model.get("stage")
        if recommendations:
            tasks.append(self._create_task(
                user,
                "weekly_plan",
                "本周筛选 5 个高匹配岗位",
                f"jojo 已按你的目标筛出 {len(recommendations)} 个岗位，先从前三个高分岗位做投递判断。",
                due_at=now + timedelta(days=7),
                priority="high",
            ))
        if stage in {"interviewing", "offer_compare"}:
            tasks.append(self._create_task(
                user,
                "interview_followup",
                "整理下一场面试准备材料",
                "把目标岗位 JD、简历项目和 3 个 STAR 故事串起来，避免临场现想。",
                due_at=now + timedelta(days=2),
                priority="high",
            ))
        if not user_model.get("skills"):
            tasks.append(self._create_task(
                user,
                "profile_completion",
                "补齐技能关键词",
                "补充 8-12 个真实技能关键词，推荐和 JD 匹配会更准。",
                due_at=now + timedelta(days=3),
            ))
        if not tasks:
            tasks.append(self._create_task(
                user,
                "career_model",
                "确认目标岗位和城市",
                "告诉 jojo 你的主攻岗位、城市和不想看的方向，先把推荐调准。",
                due_at=now + timedelta(days=3),
            ))
        return [self._serialize_task(task) for task in tasks]

    def list_tasks(self, user: User) -> List[Dict[str, Any]]:
        rows = (
            self.db.query(AgentTask)
            .filter(AgentTask.user_id == user.id, AgentTask.status == "open")
            .order_by(desc(AgentTask.priority == "high"), AgentTask.due_at, desc(AgentTask.updated_at))
            .limit(12)
            .all()
        )
        return [self._serialize_task(row) for row in rows]

    def update_task_status(self, user: User, task_id: str, status: str) -> Optional[Dict[str, Any]]:
        task = self.db.query(AgentTask).filter(AgentTask.user_id == user.id, AgentTask.task_id == task_id).first()
        if not task:
            return None
        task.status = status
        task.updated_at = datetime.utcnow()
        self.db.commit()
        self.db.refresh(task)
        return self._serialize_task(task)

    def _ranking_intention(self, user_model: Dict[str, Any]) -> Dict[str, Any]:
        salary = user_model.get("salary") or {}
        intention = {
            "position": self._primary_keyword(user_model),
            "work_cities": user_model.get("target_cities") or [],
            "salary_min": salary.get("min") or 0,
            "salary_max": salary.get("max") or 0,
        }
        if user_model.get("work_type"):
            intention["job_type"] = user_model.get("work_type")
        return intention

    def _primary_keyword(self, user_model: Dict[str, Any]) -> str:
        for value in user_model.get("target_roles") or []:
            if value:
                return value
        skills = user_model.get("skills") or []
        return " ".join(skills[:2]) if skills else ""

    def _load_jobs(self, ids: List[int]) -> List[Job]:
        if not ids:
            return []
        rows = self.db.query(Job).filter(Job.id.in_(ids), Job.is_active == True).all()
        by_id = {row.id: row for row in rows}
        return [by_id[job_id] for job_id in ids if job_id in by_id]

    def _fallback_jobs(self, excluded_ids: set, limit: int) -> List[Job]:
        query = self.db.query(Job).filter(Job.is_active == True)
        if excluded_ids:
            query = query.filter(~Job.id.in_(list(excluded_ids)))
        return (
            query.filter(or_(Job.search_quality_score >= 20, Job.search_quality_score.is_(None)))
            .order_by(desc(Job.search_quality_score), desc(Job.pub_date), desc(Job.created_at))
            .limit(limit)
            .all()
        )

    def _job_to_card(self, job: Job) -> Dict[str, Any]:
        return {
            "id": job.id,
            "title": job.title,
            "company": job.company,
            "city": job.city,
            "salary_min": job.salary_min,
            "salary_max": job.salary_max,
            "salary_raw": job.salary_raw,
            "is_remote": job.is_remote,
            "tags": job.tags or [],
            "skills": job.skills or [],
            "source": job.source,
            "url": job.url,
            "pub_date": job.pub_date.isoformat() if job.pub_date else None,
            "experience_required": job.experience_required,
            "education_required": job.education_required,
        }

    def _create_task(
        self,
        user: User,
        task_type: str,
        title: str,
        description: str,
        due_at: Optional[datetime] = None,
        priority: str = "medium",
    ) -> AgentTask:
        task = AgentTask(
            task_id=f"task_{uuid4().hex[:16]}",
            user_id=user.id,
            task_type=task_type,
            title=title,
            description=description,
            status="open",
            priority=priority,
            due_at=due_at,
            source="jojo_auto",
            metadata_json={},
            created_at=datetime.utcnow(),
            updated_at=datetime.utcnow(),
        )
        self.db.add(task)
        self.db.commit()
        self.db.refresh(task)
        return task

    def _memory_hint_task(self, user: User, reason: str) -> Dict[str, Any]:
        label = NEGATIVE_REASON_LABELS.get(reason, reason)
        task = self._create_task(
            user,
            "feedback_memory",
            f"确认是否长期屏蔽：{label}",
            "你刚刚给了负反馈。如果这是长期偏好，可以让 jojo 记住，后续推荐会避开。",
            due_at=datetime.utcnow() + timedelta(days=1),
        )
        return self._serialize_task(task)

    def _serialize_task(self, task: AgentTask) -> Dict[str, Any]:
        return {
            "task_id": task.task_id,
            "task_type": task.task_type,
            "title": task.title,
            "description": task.description,
            "status": task.status,
            "priority": task.priority,
            "due_at": task.due_at.isoformat() if task.due_at else None,
            "source": task.source,
        }
