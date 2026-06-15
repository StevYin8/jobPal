"""JD understanding, stored embeddings, and lightweight fit scoring."""
import hashlib
import re
from datetime import datetime
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session

from app.models.agent import JobEmbedding, JobIntelligence
from app.models.job import Job
from app.services.agent.utils import cosine, extract_keywords, hash_embedding, listify, truncate


class JobIntelligenceService:
    """Creates structured job understanding without blocking on an LLM call."""

    SKILL_TERMS = [
        "python", "java", "go", "golang", "c++", "cpp", "javascript", "typescript", "react", "vue",
        "node", "swift", "kotlin", "flutter", "sql", "mysql", "postgres", "redis", "kafka", "docker",
        "kubernetes", "k8s", "linux", "算法", "机器学习", "深度学习", "nlp", "llm", "大模型",
        "agent", "rag", "数据分析", "产品", "增长", "运营", "销售", "设计", "测试",
    ]

    SOFT_SKILL_TERMS = ["沟通", "协作", "抗压", " owner ", "推动", "复盘", "自驱", "学习能力", "英文", "英语"]

    def __init__(self, db: Session):
        self.db = db

    def get_or_create(self, job: Job) -> Dict[str, Any]:
        row = self.db.query(JobIntelligence).filter(JobIntelligence.job_id == job.id).first()
        parsed = self.parse_job(job)
        if row:
            return self._serialize(row)

        now = datetime.utcnow()
        row = JobIntelligence(
            job_id=job.id,
            core_skills=parsed["core_skills"],
            soft_skills=parsed["soft_skills"],
            hidden_requirements=parsed["hidden_requirements"],
            seniority=parsed["seniority"],
            role_family=parsed["role_family"],
            industry_tags=parsed["industry_tags"],
            hard_constraints=parsed["hard_constraints"],
            risk_tags=parsed["risk_tags"],
            fit_tags=parsed["fit_tags"],
            summary=parsed["summary"],
            created_at=now,
            updated_at=now,
        )
        self.db.add(row)
        self.db.commit()
        self.db.refresh(row)
        return self._serialize(row)

    def get_or_create_embedding(self, job: Job) -> Dict[str, Any]:
        text = self._job_text(job)
        text_hash = hashlib.md5(text.encode("utf-8")).hexdigest()
        row = self.db.query(JobEmbedding).filter(JobEmbedding.job_id == job.id).first()
        if row and row.text_hash == text_hash:
            return {"vector": row.vector, "backend": row.backend, "text_hash": row.text_hash}

        now = datetime.utcnow()
        vector = hash_embedding(text)
        if row:
            row.vector = vector
            row.backend = "hash_fallback"
            row.text_hash = text_hash
            row.updated_at = now
        else:
            row = JobEmbedding(
                job_id=job.id,
                vector=vector,
                backend="hash_fallback",
                text_hash=text_hash,
                created_at=now,
                updated_at=now,
            )
            self.db.add(row)
        self.db.commit()
        return {"vector": vector, "backend": "hash_fallback", "text_hash": text_hash}

    def parse_job(self, job: Job) -> Dict[str, Any]:
        text = self._job_text(job).lower()
        title = (job.title or "").lower()
        explicit_skills = [skill.lower() for skill in listify(job.skills) + listify(job.tags)]
        core_skills = []
        for skill in explicit_skills + self.SKILL_TERMS:
            if skill and skill.lower() in text and skill.lower() not in core_skills:
                core_skills.append(skill.lower())

        soft_skills = [term.strip() for term in self.SOFT_SKILL_TERMS if term.strip().lower() in text]
        hidden_requirements = []
        if any(term in text for term in ["英语", "英文", "english"]):
            hidden_requirements.append("英语/跨团队沟通")
        if any(term in text for term in ["出差", "驻场"]):
            hidden_requirements.append("可能需要出差或驻场")
        if any(term in text for term in ["抗压", "高压", "快节奏"]):
            hidden_requirements.append("高强度推进与抗压")

        risk_tags = []
        if any(term in text for term in ["外包", "派遣", "驻场"]):
            risk_tags.append("outsourcing_or_onsite_risk")
        if any(term in text for term in ["实习", "校招"]) or "intern" in title:
            risk_tags.append("junior_or_intern")
        if "高级" in title or "专家" in title or "负责人" in title:
            risk_tags.append("senior_scope")
        if not job.salary_raw and not (job.salary_min or job.salary_max):
            risk_tags.append("salary_unknown")

        hard_constraints = []
        if job.education_required:
            hard_constraints.append(f"学历要求：{job.education_required}")
        if job.experience_required:
            hard_constraints.append(f"经验要求：{job.experience_required}")

        role_family = self._role_family(job.title or "", core_skills)
        fit_tags = [role_family] if role_family else []
        if job.is_remote:
            fit_tags.append("remote")

        return {
            "core_skills": core_skills[:16],
            "soft_skills": soft_skills[:8],
            "hidden_requirements": hidden_requirements[:8],
            "seniority": self._seniority(job.title or "", job.experience_required),
            "role_family": role_family,
            "industry_tags": extract_keywords(f"{job.company_industry or ''} {job.company or ''}", limit=8),
            "hard_constraints": hard_constraints,
            "risk_tags": risk_tags,
            "fit_tags": fit_tags,
            "summary": truncate(f"{job.company} {job.title}: {job.description or job.job_responsibilities or ''}", 420),
        }

    def score_fit(self, user_model: Dict[str, Any], job: Job, intelligence: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        intelligence = intelligence or self.get_or_create(job)
        user_text = " ".join([
            " ".join(user_model.get("target_roles") or []),
            " ".join(user_model.get("skills") or []),
            " ".join(item.get("label", "") for item in user_model.get("negative_preferences") or []),
        ])
        job_text = self._job_text(job)
        vector_score = cosine(hash_embedding(user_text), hash_embedding(job_text)) if user_text.strip() else 0.0

        reasons = []
        risks = []
        next_actions = []
        score = 52 + vector_score * 24

        target_roles = " ".join(user_model.get("target_roles") or []).lower()
        if target_roles and any(term.lower() in (job.title or "").lower() for term in extract_keywords(target_roles, limit=8)):
            score += 12
            reasons.append("岗位标题贴近你的目标方向")

        user_cities = user_model.get("target_cities") or []
        job_city_text = " ".join(listify(job.city))
        if user_cities and any(city and city in job_city_text for city in user_cities):
            score += 10
            reasons.append("地点符合你的偏好")
        elif job.is_remote:
            score += 6
            reasons.append("支持远程，地点约束较低")
        elif user_cities:
            score -= 8
            risks.append("地点可能不在你的首选城市")

        user_skills = {skill.lower() for skill in user_model.get("skills") or []}
        core_skills = {skill.lower() for skill in intelligence.get("core_skills") or []}
        overlap = sorted(skill for skill in core_skills if skill in user_skills)[:6]
        gaps = sorted(skill for skill in core_skills if skill not in user_skills)[:6]
        if overlap:
            score += min(14, len(overlap) * 3)
            reasons.append("技能有交集：" + "、".join(overlap[:4]))
        if gaps:
            risks.append("需要补证据：" + "、".join(gaps[:4]))
            next_actions.append("投递前把简历项目补上这些关键词证据")

        salary = user_model.get("salary") or {}
        salary_min = salary.get("min")
        if salary_min and job.salary_max and job.salary_max < salary_min:
            score -= 18
            risks.append("薪资上限低于你的期望")

        for pref in user_model.get("negative_preferences") or []:
            label = (pref.get("label") or "").lower()
            reason = pref.get("reason")
            if reason == "salary_low" and job.salary_max and salary_min and job.salary_max < salary_min:
                score -= 10
            if reason == "outsourcing" and "outsourcing_or_onsite_risk" in (intelligence.get("risk_tags") or []):
                score -= 18
                risks.append("命中你不想看的外包/驻场风险")
            if label and any(word in self._job_text(job).lower() for word in extract_keywords(label, limit=6)):
                score -= 6

        if not next_actions:
            next_actions.append("让 jojo 生成一版针对该岗位的投递判断")
        next_actions.append("收藏后把它加入本周投递清单")

        return {
            "personalized_score": round(max(0, min(100, score)), 1),
            "reasons": reasons[:4] or ["与当前求职模型有基础匹配"],
            "risks": risks[:4],
            "next_actions": next_actions[:3],
            "skill_overlap": overlap,
            "skill_gaps": gaps,
            "intelligence": intelligence,
        }

    def _job_text(self, job: Job) -> str:
        return " ".join(str(part or "") for part in [
            job.title,
            job.company,
            job.company_industry,
            job.description,
            job.job_requirements,
            job.job_responsibilities,
            " ".join(listify(job.tags)),
            " ".join(listify(job.skills)),
        ])

    def _role_family(self, title: str, skills: List[str]) -> str:
        text = f"{title} {' '.join(skills)}".lower()
        mapping = [
            ("ai_agent", ["agent", "rag", "llm", "大模型", "nlp"]),
            ("backend", ["后端", "java", "python", "go", "服务端"]),
            ("frontend", ["前端", "react", "vue", "javascript", "typescript"]),
            ("product", ["产品", "pm", "增长"]),
            ("data", ["数据", "sql", "bi", "分析"]),
            ("design", ["设计", "ui", "ux"]),
            ("operation", ["运营", "内容", "用户"]),
        ]
        for family, terms in mapping:
            if any(term in text for term in terms):
                return family
        return "general"

    def _seniority(self, title: str, experience: Optional[str]) -> str:
        text = f"{title} {experience or ''}".lower()
        if any(term in text for term in ["实习", "校招", "应届", "intern"]):
            return "junior"
        if any(term in text for term in ["高级", "专家", "负责人", "leader", "5-10", "5年以上"]):
            return "senior"
        if any(term in text for term in ["3-5", "3年以上", "中级"]):
            return "mid"
        return "unknown"

    def _serialize(self, row: JobIntelligence) -> Dict[str, Any]:
        return {
            "job_id": row.job_id,
            "core_skills": row.core_skills or [],
            "soft_skills": row.soft_skills or [],
            "hidden_requirements": row.hidden_requirements or [],
            "seniority": row.seniority,
            "role_family": row.role_family,
            "industry_tags": row.industry_tags or [],
            "hard_constraints": row.hard_constraints or [],
            "risk_tags": row.risk_tags or [],
            "fit_tags": row.fit_tags or [],
            "summary": row.summary,
            "parser_version": row.parser_version,
        }

