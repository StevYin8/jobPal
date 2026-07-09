"""Built-in Jojo tools backed by existing JobPal services and models."""
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional

from sqlalchemy import String, cast, desc, or_

from app.models.agent import AgentTask
from app.models.job import CompanyProfile, Job
from app.models.saved_job import SavedJob
from app.models.tool_calling import AiGeneratedArtifact
from app.models.user_sync import UserInterview, UserJob
from app.services.application_link_extractor import get_application_link_extractor
from app.services.agent.memory_service import MemoryService
from app.services.agent.rag_service import RAGService
from app.services.agent.tool_calling.errors import ToolExecutionError
from app.services.agent.tool_calling.registry import BaseTool, ToolRegistry
from app.services.agent.tool_calling.schemas import RiskLevel, SideEffectLevel, ToolExecutionContext, ToolSpec, ToolStatus
from app.services.agent.tool_calling.tracing import new_id
from app.services.agent.utils import (
    extract_keywords,
    extract_primary_resume_text,
    extract_selected_job,
    job_to_jd_text,
    listify,
    normalize_job_signature,
    normalize_job_signature_list,
    truncate,
)
from app.services.ai_service import AIService, AIServiceError
from app.services.job_quality import complete_job_filter


MIN_RECOMMENDED_JOB_QUALITY_SCORE = 20


def object_schema(required: Optional[List[str]] = None, properties: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    return {
        "type": "object",
        "additionalProperties": False,
        "required": required or [],
        "properties": properties or {},
    }


def string_prop(description: str = "", default: Optional[str] = None, max_length: Optional[int] = None) -> Dict[str, Any]:
    prop = {"type": "string", "description": description}
    if default is not None:
        prop["default"] = default
    if max_length:
        prop["maxLength"] = max_length
    return prop


class JojoTool(BaseTool):
    def __init__(self, ai_service: Optional[AIService] = None):
        self.ai_service = ai_service or AIService()

    def _create_artifact(
        self,
        context: ToolExecutionContext,
        artifact_type: str,
        title: str,
        payload: Dict[str, Any],
        status: str = "draft",
    ) -> AiGeneratedArtifact:
        if not context.db:
            raise ToolExecutionError("Database session is required to save generated artifacts.")
        row = AiGeneratedArtifact(
            id=new_id("artifact"),
            user_id=context.user_id,
            conversation_id=context.conversation_id,
            artifact_type=artifact_type,
            title=title,
            status=status,
            payload=payload,
            source_tool_call_id=context.metadata.get("tool_call_id"),
            created_at=datetime.utcnow(),
            updated_at=datetime.utcnow(),
        )
        context.db.add(row)
        context.db.commit()
        return row

    def _artifact_payload(self, row: AiGeneratedArtifact) -> Dict[str, Any]:
        return {
            "artifact_id": row.id,
            "artifact_type": row.artifact_type,
            "title": row.title,
            "status": row.status,
            "payload": row.payload,
            "created_at": row.created_at.isoformat() if row.created_at else None,
        }

    def _assign_sqlite_pk(self, context: ToolExecutionContext, row: Any, model: Any) -> None:
        bind = getattr(context.db, "bind", None) if context.db else None
        if not bind or getattr(bind.dialect, "name", "") != "sqlite" or getattr(row, "id", None):
            return
        last = context.db.query(model.id).order_by(desc(model.id)).first()
        row.id = int((last[0] if last else 0) or 0) + 1


class MemoryReadTool(JojoTool):
    spec = ToolSpec(
        name="memory.read",
        version="1.0.0",
        display_name="读取 Jojo 记忆",
        description="读取用户已确认的长期职业记忆、目标和偏好。",
        category="memory",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["memory_reader"],
        input_schema=object_schema(properties={
            "query": string_prop("检索问题或主题"),
            "limit": {"type": "integer", "minimum": 1, "maximum": 20, "default": 8},
        }),
        output_schema=object_schema(properties={"memories": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            return {"result": {"memories": []}, "summary": "未连接数据库，无法读取记忆。"}
        memories = MemoryService(context.db).search_memory(
            context.user,
            arguments.get("query") or "",
            intent="general_qa",
            limit=arguments.get("limit") or 8,
            include_candidates=False,
        )
        return {
            "result": {"memories": memories},
            "summary": f"读取到 {len(memories)} 条可用 Jojo 记忆。",
        }


class ResumeParseTool(JojoTool):
    spec = ToolSpec(
        name="resume.parse",
        version="1.0.0",
        display_name="简历解析",
        description="解析用户默认简历或指定简历，提取正文、章节和技能关键词。",
        category="resume",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["resume_parser"],
        input_schema=object_schema(properties={
            "resume_file_id": string_prop("用户上传简历文件 ID，default 表示当前默认简历", default="default"),
            "resume_text": string_prop("简历正文；缺省时读取当前上下文里的默认简历", max_length=12000),
            "parse_mode": {"type": "string", "enum": ["basic", "detailed"], "default": "detailed"},
        }),
        output_schema=object_schema(required=["resume_id", "sections", "skills"], properties={
            "resume_id": {"type": "string"},
            "sections": {"type": "array"},
            "skills": {"type": "array"},
        }),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        resume_text = arguments.get("resume_text") or extract_primary_resume_text(context.agent_context)
        warnings = []
        if not resume_text:
            warnings.append("缺少可读取的简历正文。")
        sections = self._sections(resume_text)
        skills = extract_keywords(resume_text, 24)
        resume_id = arguments.get("resume_file_id") or "default"
        return {
            "result": {
                "resume_id": resume_id,
                "sections": sections,
                "skills": skills,
                "text_preview": truncate(resume_text, 1200),
            },
            "summary": f"已解析简历，识别到 {len(sections)} 个章节和 {len(skills)} 个技能/关键词。",
            "warnings": warnings,
        }

    def _sections(self, text: str) -> List[Dict[str, Any]]:
        if not text:
            return []
        labels = ["教育", "工作", "项目", "技能", "证书", "经历", "summary", "experience", "project", "skill"]
        sections = []
        for line in text.splitlines():
            clean = line.strip()
            if not clean:
                continue
            if any(label.lower() in clean.lower() for label in labels) and len(clean) <= 40:
                sections.append({"title": clean, "content_preview": ""})
            elif sections:
                sections[-1]["content_preview"] = truncate((sections[-1].get("content_preview") or "") + " " + clean, 280)
        if not sections:
            sections.append({"title": "简历正文", "content_preview": truncate(text, 600)})
        return sections[:12]


class JDParseTool(JojoTool):
    spec = ToolSpec(
        name="jd.parse",
        version="1.0.0",
        display_name="JD 解析",
        description="解析职位描述，提取职责、要求、技能标签和岗位信息。",
        category="jd",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["jd_parser"],
        input_schema=object_schema(properties={
            "jd_text": string_prop("JD 原文", max_length=12000),
            "job_id": string_prop("JobPal 岗位 ID"),
            "source": string_prop("JD 来源", default="jojo_tool_call"),
        }),
        output_schema=object_schema(properties={"parsed": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        jd_text = self._jd_text(arguments, context)
        if len(jd_text.strip()) < 80:
            return {
                "result": {"parsed": None, "missing": ["target_jd_text"]},
                "summary": "缺少足够完整的 JD 文本，暂时无法真实解析。",
                "warnings": ["请提供 JD 文本、岗位链接或选择一个岗位。"],
            }
        try:
            parsed, usage = self.ai_service.parse_jd(jd_text=jd_text[:6000], source=arguments.get("source") or "jojo_tool_call")
        except AIServiceError as exc:
            raise ToolExecutionError(exc.message, error_code=exc.code)
        return {
            "result": {"parsed": parsed, "usage": usage},
            "summary": f"已解析 JD：{parsed.get('job_title') or '目标岗位'}。",
        }

    def _jd_text(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> str:
        if arguments.get("jd_text"):
            return arguments["jd_text"]
        job_id = arguments.get("job_id")
        if job_id and context.db:
            try:
                job = context.db.query(Job).filter(Job.id == int(job_id)).first()
            except (TypeError, ValueError):
                job = None
            if job:
                return "\n".join(
                    part for part in [
                        job.description,
                        job.job_requirements,
                        job.job_responsibilities,
                        " ".join(listify(job.skills)),
                    ]
                    if part
                )
        selected_job = extract_selected_job(context.agent_context)
        jd_text = job_to_jd_text(selected_job)
        if jd_text:
            return jd_text
        for item in context.evidence:
            if item.get("source_type") == "job_description" and item.get("content"):
                return item["content"]
        return ""


class JobSearchTool(JojoTool):
    spec = ToolSpec(
        name="job.search",
        version="1.0.0",
        display_name="岗位搜索",
        description="从 JobPal 岗位库按岗位、城市、公司类型和关键词搜索候选岗位。",
        category="job",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["job_search"],
        input_schema=object_schema(required=["query"], properties={
            "query": string_prop("搜索关键词", max_length=200),
            "city": string_prop("城市"),
            "company_type": {"type": "array", "items": {"type": "string"}},
            "exclude_job_ids": {"type": "array", "items": {"type": "string"}, "maxItems": 50},
            "exclude_job_signatures": {"type": "array", "items": {"type": "string"}, "maxItems": 50},
            "limit": {"type": "integer", "minimum": 1, "maximum": 50, "default": 10},
        }),
        output_schema=object_schema(properties={"matched_jobs": {"type": "array"}}),
        cache_enabled=True,
        cache_ttl_seconds=600,
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        try:
            limit = int(arguments.get("limit") or 10)
        except (TypeError, ValueError):
            limit = 10
        limit = max(1, min(limit, 50))
        if not context.db:
            return {"result": {"matched_jobs": []}, "summary": "未连接岗位库，未找到候选岗位。"}

        query_text = arguments.get("query") or ""
        requested_city = arguments.get("city")
        excluded_ids = self._excluded_job_ids(arguments)
        excluded_signatures = self._excluded_job_signatures(arguments)
        evidence_ids = self._evidence_job_ids(context.evidence)
        if excluded_ids:
            evidence_ids = [job_id for job_id in evidence_ids if str(job_id) not in excluded_ids]
        if evidence_ids:
            evidence_query = self._base_query(context.db, requested_city).filter(Job.id.in_(evidence_ids))
            evidence_rows = evidence_query.all()
            evidence_rows = self._filter_excluded_rows(evidence_rows, excluded_ids, excluded_signatures)
            order = {job_id: index for index, job_id in enumerate(evidence_ids)}
            evidence_rows.sort(key=lambda row: order.get(int(row.id), len(order)))
            evidence_jobs = [self._job_from_model(row) for row in self._unique_company_rows(evidence_rows, limit)]
            if evidence_jobs:
                return {
                    "result": {"matched_jobs": evidence_jobs},
                    "sources": [{"type": "rag_evidence_job_ids", "count": len(evidence_jobs)}],
                    "summary": f"已从 JobPal 职位库证据中找到 {len(evidence_jobs)} 个候选岗位。",
                }

        filters = []
        keywords = self._search_keywords(query_text, requested_city)
        for keyword in keywords:
            pattern = f"%{keyword}%"
            filters.extend([
                Job.title.ilike(pattern),
                Job.company.ilike(pattern),
                Job.description.ilike(pattern),
                Job.search_text.ilike(pattern),
            ])
        query = self._base_query(context.db, requested_city)
        if excluded_ids:
            query = query.filter(~Job.id.in_([int(job_id) for job_id in excluded_ids if job_id.isdigit()]))
        if filters:
            query = query.filter(or_(*filters))
        rows = (
            query.order_by(desc(Job.search_quality_score), desc(Job.pub_date), desc(Job.created_at))
            .limit(max(limit * 30, 100) + len(excluded_ids) + len(excluded_signatures) * 2)
            .all()
        )
        rows = self._filter_excluded_rows(rows, excluded_ids, excluded_signatures)
        rows.sort(
            key=lambda row: (
                self._query_relevance_score(row, keywords),
                float(row.search_quality_score or 0),
                self._timestamp_sort_value(row.pub_date),
                self._timestamp_sort_value(row.created_at),
            ),
            reverse=True,
        )
        rows = self._unique_company_rows(rows, limit)
        jobs = [self._job_from_model(row) for row in rows]
        return {
            "result": {"matched_jobs": jobs},
            "sources": [{
                "type": "jobpal_jobs",
                "count": len(jobs),
                "excluded_count": len(excluded_ids),
                "excluded_signature_count": len(excluded_signatures),
            }],
            "summary": f"已搜索到 {len(jobs)} 个候选岗位。",
        }

    def _base_query(self, db: Any, city: Optional[str] = None):
        query = db.query(Job).filter(
            Job.is_active == True,
            complete_job_filter(),
            Job.search_quality_score >= MIN_RECOMMENDED_JOB_QUALITY_SCORE,
        )
        if city:
            query = query.filter(cast(Job.city, String).ilike(f"%{city}%"))
        return query

    def _evidence_job_ids(self, evidence: List[Dict[str, Any]]) -> List[int]:
        job_ids: List[int] = []
        for item in evidence:
            if item.get("source_type") != "job_description":
                continue
            metadata = item.get("metadata") or {}
            raw_id = item.get("job_id") or metadata.get("job_id") or item.get("source_id")
            try:
                job_id = int(raw_id)
            except (TypeError, ValueError):
                continue
            if job_id not in job_ids:
                job_ids.append(job_id)
        return job_ids

    def _excluded_job_ids(self, arguments: Dict[str, Any]) -> set:
        excluded = set()
        for value in listify(arguments.get("exclude_job_ids")):
            text = str(value or "").strip()
            if text:
                excluded.add(text)
        return excluded

    def _excluded_job_signatures(self, arguments: Dict[str, Any]) -> set:
        return set(normalize_job_signature_list(arguments.get("exclude_job_signatures")))

    def _row_signature(self, row: Job) -> str:
        return normalize_job_signature(row.company, row.title)

    def _filter_excluded_rows(self, rows: List[Job], excluded_ids: set, excluded_signatures: set) -> List[Job]:
        if not excluded_ids and not excluded_signatures:
            return rows
        filtered = []
        for row in rows:
            if str(row.id) in excluded_ids:
                continue
            if self._row_signature(row) in excluded_signatures:
                continue
            filtered.append(row)
        return filtered

    def _unique_company_rows(self, rows: List[Job], limit: int) -> List[Job]:
        selected: List[Job] = []
        seen_companies = set()
        for row in rows:
            company_key = str(row.company or "").strip().lower()
            if not company_key or company_key in seen_companies:
                continue
            seen_companies.add(company_key)
            selected.append(row)
            if len(selected) >= limit:
                break
        return selected

    def _search_keywords(self, query_text: str, requested_city: Optional[str] = None) -> List[str]:
        raw_keywords = extract_keywords(query_text, 12)
        noisy_fragments = ("推荐", "真实", "相关岗位", "几个", "岗位", "职位")
        keywords = [
            keyword for keyword in raw_keywords
            if keyword != requested_city and not any(fragment in keyword for fragment in noisy_fragments)
        ]
        query_lower = str(query_text or "").lower()
        priority_terms = [
            ("ai", "ai"),
            ("大模型", "大模型"),
            ("llm", "llm"),
            ("agent", "agent"),
            ("rag", "rag"),
            ("后端", "后端"),
            ("应用", "应用"),
            ("工程", "工程"),
            ("平台", "平台"),
        ]
        for needle, term in priority_terms:
            if needle in query_lower and term not in keywords:
                keywords.append(term)
        return keywords[:10] or [str(query_text or "目标岗位").strip()]

    def _query_relevance_score(self, job: Job, keywords: List[str]) -> float:
        company = str(job.company or "").lower()
        title = str(job.title or "").lower()
        search_text = str(job.search_text or "").lower()
        description = str(job.description or "").lower()
        skills = " ".join(listify(job.skills)).lower()
        tags = " ".join(listify(job.tags)).lower()
        score = 0.0
        for keyword in keywords:
            term = str(keyword or "").strip().lower()
            if not term:
                continue
            if term in company:
                score += 12
            if term in title:
                score += 8
            if term in skills or term in tags:
                score += 4
            if term in search_text:
                score += 2
            if term in description:
                score += 1
        return score

    def _timestamp_sort_value(self, value: Any) -> float:
        if not value:
            return 0.0
        try:
            return float(value.timestamp())
        except Exception:
            return 0.0

    def _job_from_model(self, job: Job) -> Dict[str, Any]:
        return {
            "source_id": str(job.id),
            "job_id": job.id,
            "id": job.id,
            "title": job.title,
            "company": job.company,
            "city": job.city,
            "salary": job.salary_raw,
            "salary_raw": job.salary_raw,
            "salary_min": job.salary_min,
            "salary_max": job.salary_max,
            "experience_required": job.experience_required,
            "education_required": job.education_required,
            "is_remote": job.is_remote,
            "tags": job.tags or [],
            "skills": job.skills or [],
            "url": job.url,
            "application_url": job.application_url,
            "score": float(job.search_quality_score or 0),
        }


class JobMatchScoreTool(JojoTool):
    spec = ToolSpec(
        name="job.match_score",
        version="1.0.0",
        display_name="岗位匹配度计算",
        description="计算简历和 JD 或岗位之间的匹配分、优势、缺口和建议。",
        category="job",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["resume_jd_matcher", "match_engine"],
        input_schema=object_schema(properties={
            "resume_id": string_prop("简历 ID"),
            "resume_text": string_prop("简历正文", max_length=12000),
            "jd_text": string_prop("JD 正文", max_length=12000),
            "job_ids": {"type": "array", "items": {"type": "string"}, "maxItems": 20},
            "target_role": string_prop("目标岗位"),
        }),
        output_schema=object_schema(properties={"match": {"type": "object"}}),
        cache_enabled=True,
        cache_ttl_seconds=1800,
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        resume_text = arguments.get("resume_text") or extract_primary_resume_text(context.agent_context)
        jd_text = arguments.get("jd_text") or self._jd_text_from_context(arguments, context)
        selected_job = extract_selected_job(context.agent_context)
        job_title = arguments.get("target_role") or selected_job.get("title") or selected_job.get("position")
        company_name = selected_job.get("company")
        location = selected_job.get("city") or selected_job.get("location")
        salary = selected_job.get("salary")

        if len((resume_text or "").strip()) < 80:
            return {
                "result": {"match": None, "missing": ["resume_text"]},
                "summary": "缺少可读取的简历正文，无法进行真实简历-JD 匹配。",
                "warnings": ["请上传或选择一份可读取的简历。"],
            }
        try:
            if len((jd_text or "").strip()) >= 80:
                match, usage = self.ai_service.match_jd(
                    resume_text=resume_text[:8000],
                    jd_text=jd_text[:6000],
                    job_title=job_title,
                    output_language="zh",
                )
            else:
                match, usage = self.ai_service.match_jd_infer(
                    resume_text=resume_text[:8000],
                    job_title=job_title,
                    company_name=company_name,
                    location=str(location) if location else None,
                    salary=salary,
                    output_language="zh",
                )
        except AIServiceError as exc:
            raise ToolExecutionError(exc.message, error_code=exc.code)
        return {
            "result": {"match": match, "usage": usage},
            "summary": match.get("summary") or f"已完成 {job_title or '目标岗位'} 的匹配度分析。",
        }

    def _jd_text_from_context(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> str:
        job_ids = arguments.get("job_ids") or []
        if job_ids and context.db:
            try:
                job = context.db.query(Job).filter(Job.id == int(job_ids[0])).first()
            except (TypeError, ValueError):
                job = None
            if job:
                return "\n".join(part for part in [job.description, job.job_requirements, job.job_responsibilities] if part)
        selected_job = extract_selected_job(context.agent_context)
        jd_text = job_to_jd_text(selected_job)
        if jd_text:
            return jd_text
        for item in context.evidence:
            if item.get("source_type") == "job_description" and item.get("content"):
                return item["content"]
        return ""


class SkillExtractTool(JojoTool):
    spec = ToolSpec(
        name="skill.extract",
        version="1.0.0",
        display_name="技能抽取",
        description="从简历、JD 或任意职业文本中抽取技能关键词。",
        category="skill",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        input_schema=object_schema(required=["text"], properties={
            "text": string_prop("待抽取文本", max_length=12000),
            "limit": {"type": "integer", "minimum": 1, "maximum": 80, "default": 20},
        }),
        output_schema=object_schema(properties={"skills": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        skills = extract_keywords(arguments.get("text") or "", arguments.get("limit") or 20)
        return {"result": {"skills": skills}, "summary": f"已抽取 {len(skills)} 个技能/关键词。"}


class SkillGapAnalyzeTool(JojoTool):
    spec = ToolSpec(
        name="skill.gap_analyze",
        version="1.0.0",
        display_name="技能差距分析",
        description="比较用户已有技能和目标 JD/岗位要求，输出匹配项与差距。",
        category="skill",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["skill_gap_analyzer"],
        input_schema=object_schema(properties={
            "known_skills": {"type": "array", "items": {"type": "string"}},
            "required_skills": {"type": "array", "items": {"type": "string"}},
            "target_text": string_prop("目标岗位或 JD 文本", max_length=12000),
        }),
        output_schema=object_schema(properties={"matched_skills": {"type": "array"}, "skill_gaps": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        known = {str(item).lower() for item in listify(arguments.get("known_skills"))}
        if not known:
            profile = context.agent_context.get("account_profile") or {}
            summary_profile = (context.agent_context.get("context_summary") or {}).get("profile") or {}
            for source in [profile.get("skills"), summary_profile.get("skills")]:
                for item in listify(source):
                    known.add(str(item).lower())

        required = {str(item).lower() for item in listify(arguments.get("required_skills"))}
        target_text = arguments.get("target_text") or ""
        if not required:
            for item in context.evidence:
                for skill in listify((item.get("metadata") or {}).get("skills")):
                    required.add(str(skill).lower())
                target_text += " " + str(item.get("content") or "")
        if not required:
            request_message = getattr(context.request, "message", "") if context.request else ""
            required.update(extract_keywords(target_text or request_message, 12))

        gaps = sorted(skill for skill in required if skill and skill not in known)[:12]
        matches = sorted(skill for skill in required if skill and skill in known)[:12]
        return {
            "result": {"matched_skills": matches, "skill_gaps": gaps},
            "summary": f"已完成技能差距分析：匹配 {len(matches)} 项，缺口 {len(gaps)} 项。",
        }


class ResumeOptimizeSuggestionsTool(JojoTool):
    spec = ToolSpec(
        name="resume.optimize_suggestions",
        version="1.0.0",
        display_name="简历优化建议",
        description="基于目标岗位/JD 生成简历改写建议；不会覆盖原简历文件。",
        category="resume",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["resume_optimizer", "resume_rewriter"],
        input_schema=object_schema(properties={
            "resume_text": string_prop("简历正文", max_length=12000),
            "target_job_title": string_prop("目标岗位"),
            "target_jd_text": string_prop("目标 JD", max_length=12000),
            "instruction": string_prop("用户改写要求"),
            "force": {"type": "boolean", "default": False},
        }),
        output_schema=object_schema(properties={"optimized_resume": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        resume_text = arguments.get("resume_text") or extract_primary_resume_text(context.agent_context)
        jd_text = arguments.get("target_jd_text") or job_to_jd_text(extract_selected_job(context.agent_context))
        target = arguments.get("target_job_title") or extract_selected_job(context.agent_context).get("title")
        if len((resume_text or "").strip()) < 80:
            return {
                "result": {"optimized_resume": None, "missing": ["resume_text"]},
                "summary": "缺少可读取的简历正文，无法生成真实简历优化建议。",
                "warnings": ["请上传或选择一份可读取的简历。"],
            }
        message = (arguments.get("instruction") or getattr(context.request, "message", "") or "")
        if context.request and not arguments.get("force") and not any(word in message for word in ["改写", "优化", "重写", "生成版本", "直接改"]):
            return {
                "result": {"optimized_resume": None, "reason": "用户未明确要求生成改写版本。"},
                "summary": "用户未明确要求生成改写版本，暂不调用简历改写。",
            }
        try:
            optimized, usage = self.ai_service.optimize_resume(
                resume_text=resume_text[:9000],
                target_job_title=target,
                target_jd_text=jd_text[:6000] if jd_text else None,
                language="zh",
                tone="professional",
            )
        except AIServiceError as exc:
            raise ToolExecutionError(exc.message, error_code=exc.code)
        return {
            "result": {"optimized_resume": optimized, "usage": usage},
            "summary": "已生成简历优化建议，不会覆盖原文件。",
        }


class ResumeVersionCreateTool(JojoTool):
    spec = ToolSpec(
        name="resume.version_create",
        version="1.0.0",
        display_name="保存简历版本",
        description="把 Jojo 生成的目标岗位简历内容保存为可追踪的新版本；不会覆盖用户原始简历。",
        category="resume",
        risk_level=RiskLevel.L2,
        side_effect_level=SideEffectLevel.USER_VISIBLE_WRITE,
        requires_approval=True,
        aliases=["resume_version_create"],
        input_schema=object_schema(required=["title"], properties={
            "title": string_prop("简历版本标题", max_length=255),
            "content": string_prop("简历版本正文或 Markdown", max_length=20000),
            "target_job_title": string_prop("目标岗位", max_length=255),
            "source_resume_id": string_prop("来源简历 ID", max_length=80),
            "notes": string_prop("版本备注", max_length=1000),
        }),
        output_schema=object_schema(properties={"resume_version": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        content = arguments.get("content") or extract_primary_resume_text(context.agent_context)
        if len((content or "").strip()) < 80:
            raise ToolExecutionError("缺少可保存的简历版本正文。", error_code="TOOL_VALIDATION_FAILED")
        payload = {
            "content": content,
            "target_job_title": arguments.get("target_job_title"),
            "source_resume_id": arguments.get("source_resume_id"),
            "notes": arguments.get("notes"),
            "created_by": "jojo_tool_call",
        }
        row = self._create_artifact(
            context,
            artifact_type="resume_version",
            title=arguments["title"],
            payload=payload,
        )
        return {
            "result": {"resume_version": self._artifact_payload(row)},
            "summary": f"已保存简历版本：{row.title}",
        }


class CompanySearchTool(JojoTool):
    spec = ToolSpec(
        name="company.search",
        version="1.0.0",
        display_name="公司信息查询",
        description="从岗位库中汇总公司相关岗位、城市和技能信息。",
        category="company",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["company_search"],
        input_schema=object_schema(required=["query"], properties={
            "query": string_prop("公司名或关键词"),
            "limit": {"type": "integer", "minimum": 1, "maximum": 20, "default": 8},
        }),
        output_schema=object_schema(properties={"companies": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            return {"result": {"companies": []}, "summary": "未连接数据库，无法查询公司信息。"}
        pattern = f"%{arguments.get('query') or ''}%"
        rows = (
            context.db.query(Job)
            .filter(Job.is_active == True, complete_job_filter(), or_(Job.company.ilike(pattern), Job.company_intro.ilike(pattern)))
            .order_by(desc(Job.search_quality_score), desc(Job.pub_date))
            .limit(arguments.get("limit") or 8)
            .all()
        )
        companies = []
        seen = set()
        for job in rows:
            if job.company in seen:
                continue
            seen.add(job.company)
            companies.append({
                "company": job.company,
                "industry": job.company_industry,
                "city": job.city,
                "sample_role": job.title,
                "skills": job.skills or [],
            })
        return {"result": {"companies": companies}, "summary": f"找到 {len(companies)} 个相关公司。"}


class CompanyResearchTool(JojoTool):
    spec = ToolSpec(
        name="company.research",
        version="1.0.0",
        display_name="公司研究",
        description="汇总公司画像、在招岗位、技能栈、城市、风险提示和投递切入点。",
        category="company",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["company_research"],
        input_schema=object_schema(required=["query"], properties={
            "query": string_prop("公司名或关键词", max_length=255),
            "limit": {"type": "integer", "minimum": 1, "maximum": 20, "default": 8},
        }),
        output_schema=object_schema(properties={"company_research": {"type": "object"}}),
        cache_enabled=True,
        cache_ttl_seconds=1800,
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            return {"result": {"company_research": None}, "summary": "未连接数据库，无法研究公司。"}
        query_text = arguments.get("query") or ""
        pattern = f"%{query_text}%"
        profile = (
            context.db.query(CompanyProfile)
            .filter(or_(CompanyProfile.company_name.ilike(pattern), CompanyProfile.company_name_en.ilike(pattern)))
            .first()
        )
        rows = (
            context.db.query(Job)
            .filter(Job.is_active == True, complete_job_filter(), Job.company.ilike(pattern))
            .order_by(desc(Job.search_quality_score), desc(Job.pub_date))
            .limit(arguments.get("limit") or 8)
            .all()
        )
        skills = []
        cities = []
        roles = []
        for job in rows:
            roles.append({"job_id": job.id, "title": job.title, "url": job.url, "salary": job.salary_raw})
            for skill in listify(job.skills):
                if skill not in skills:
                    skills.append(skill)
            for city in listify(job.city):
                if city not in cities:
                    cities.append(city)
        result = {
            "company": profile.company_name if profile else (rows[0].company if rows else query_text),
            "profile": {
                "title": profile.title if profile else None,
                "description": truncate(profile.description, 900) if profile else None,
                "category": profile.category if profile else None,
            },
            "open_roles": roles,
            "cities": cities[:8],
            "skills": skills[:20],
            "risk_notes": ["公司画像可能来自缓存或岗位库聚合，关键决策前建议二次核验。"] if not profile else [],
        }
        return {"result": {"company_research": result}, "summary": f"已完成 {result['company']} 的公司研究。"}


class JobApplicationLinkExtractTool(JojoTool):
    spec = ToolSpec(
        name="job.application_link_extract",
        version="1.0.0",
        display_name="提取投递链接",
        description="从岗位记录或 JD 文本中提取官方投递链接。",
        category="job",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["application_link_extract"],
        input_schema=object_schema(properties={
            "job_id": string_prop("JobPal 岗位 ID"),
            "jd_text": string_prop("JD 原文", max_length=12000),
        }),
        output_schema=object_schema(properties={"application_link": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        jd_text = arguments.get("jd_text") or ""
        job_payload = None
        job_id = arguments.get("job_id")
        if job_id and context.db:
            try:
                job = context.db.query(Job).filter(Job.id == int(job_id)).first()
            except (TypeError, ValueError):
                job = None
            if job:
                job_payload = {
                    "job_id": job.id,
                    "title": job.title,
                    "company": job.company,
                    "source_url": job.url,
                }
                if job.application_url:
                    return {
                        "result": {"application_link": {**job_payload, "url": job.application_url, "source": "job.application_url"}},
                        "summary": "已找到岗位库中的官方投递链接。",
                    }
                jd_text = "\n".join(part for part in [job.description, job.job_requirements, job.url] if part)
        url = get_application_link_extractor().extract_application_link(jd_text)
        return {
            "result": {"application_link": {**(job_payload or {}), "url": url, "source": "jd_text" if url else None}},
            "summary": "已提取投递链接。" if url else "未在当前 JD 中找到明确投递链接。",
            "warnings": [] if url else ["可以尝试提供更完整的 JD 或公司招聘页链接。"],
        }


class JobSaveTool(JojoTool):
    spec = ToolSpec(
        name="job.save",
        version="1.0.0",
        display_name="收藏岗位",
        description="把岗位加入用户 JobPal 收藏/短名单。",
        category="job",
        risk_level=RiskLevel.L1,
        side_effect_level=SideEffectLevel.INTERNAL_WRITE,
        aliases=["job_shortlist_create", "job_save"],
        input_schema=object_schema(required=["job_id"], properties={
            "job_id": string_prop("JobPal 岗位 ID"),
            "reason": string_prop("收藏原因", max_length=1000),
        }),
        output_schema=object_schema(properties={"saved_job": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to save jobs.")
        try:
            job_id = int(arguments["job_id"])
        except (TypeError, ValueError):
            raise ToolExecutionError("Invalid job_id.", error_code="TOOL_VALIDATION_FAILED")
        job = context.db.query(Job).filter(Job.id == job_id, Job.is_active == True).first()
        if not job:
            raise ToolExecutionError("Job not found.", error_code="TOOL_RESULT_EMPTY")
        row = context.db.query(SavedJob).filter(SavedJob.user_id == context.user_id, SavedJob.job_id == job_id).first()
        created = row is None
        if created:
            row = SavedJob(user_id=context.user_id, job_id=job_id)
            self._assign_sqlite_pk(context, row, SavedJob)
            context.db.add(row)
            context.db.commit()
        return {
            "result": {
                "saved_job": {
                    "job_id": job.id,
                    "title": job.title,
                    "company": job.company,
                    "created": created,
                    "reason": arguments.get("reason"),
                }
            },
            "summary": f"{'已收藏' if created else '岗位已在收藏中'}：{job.company} / {job.title}",
        }


class InterviewQuestionGenerateTool(JojoTool):
    spec = ToolSpec(
        name="interview.question_generate",
        version="1.0.0",
        display_name="面试题生成",
        description="基于目标岗位/JD/简历生成技术题、项目追问和行为题。",
        category="interview",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["interview_generator", "interview_question_generator", "star_answer_generator"],
        input_schema=object_schema(properties={
            "target_role": string_prop("目标岗位"),
            "skills": {"type": "array", "items": {"type": "string"}},
            "question_count": {"type": "integer", "minimum": 1, "maximum": 20, "default": 6},
        }),
        output_schema=object_schema(properties={"technical_questions": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        target = arguments.get("target_role")
        if not target and context.evidence:
            target = context.evidence[0].get("title")
        target = target or "目标岗位"
        skills = listify(arguments.get("skills"))
        if not skills and context.evidence:
            skills = listify((context.evidence[0].get("metadata") or {}).get("skills"))[:5]
        questions = [
            f"请结合你的项目说明为什么适合 {target}？",
            "你遇到过最复杂的技术问题是什么，如何定位和解决？",
            "如果线上故障影响用户，你会如何止损、排查和复盘？",
            "请讲一个你从 0 到 1 推进项目的经历。",
        ]
        questions.extend([f"{skill} 在项目里具体怎么用？" for skill in skills[:6]])
        count = arguments.get("question_count") or 6
        return {
            "result": {"technical_questions": questions[:count], "seven_day_plan_hint": "按 JD 技能、项目深挖、行为题、反问问题分配练习。"},
            "summary": f"已生成 {min(count, len(questions))} 道面试准备题。",
        }


class CareerPlanTool(JojoTool):
    spec = ToolSpec(
        name="career.plan",
        version="1.0.0",
        display_name="职业路径规划",
        description="基于候选岗位和用户目标生成 7/30/90 天职业行动方向。",
        category="planning",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["career_path_planner"],
        input_schema=object_schema(properties={
            "candidate_roles": {"type": "array", "items": {"type": "string"}},
        }),
        output_schema=object_schema(properties={"recommended_paths": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        roles = listify(arguments.get("candidate_roles"))
        if not roles:
            for item in context.evidence[:4]:
                title = (item.get("title") or "").split(" - ", 1)[-1]
                if title and title not in roles:
                    roles.append(title)
        if not roles:
            roles = ["后端开发", "LLM 应用工程师", "AI Agent 工程师"]
        return {
            "result": {
                "recommended_paths": [
                    {"role": role, "match_score_hint": max(62, 86 - index * 7)}
                    for index, role in enumerate(roles[:3])
                ],
                "plan_horizon": ["7 天验证方向", "30 天补强技能", "90 天沉淀项目"],
            },
            "summary": "已生成职业路径建议。",
        }


class TaskCreateTool(JojoTool):
    spec = ToolSpec(
        name="task.create",
        version="1.0.0",
        display_name="创建职业任务",
        description="在用户 Career Task Graph 中创建一个内部求职任务。",
        category="task",
        risk_level=RiskLevel.L1,
        side_effect_level=SideEffectLevel.INTERNAL_WRITE,
        input_schema=object_schema(required=["title", "task_type"], properties={
            "title": string_prop("任务标题", max_length=255),
            "task_type": {"type": "string", "enum": ["resume", "skill", "job_search", "application", "interview", "offer", "reflection"]},
            "priority": {"type": "string", "enum": ["low", "medium", "high", "urgent"], "default": "medium"},
            "deadline": {"type": "string", "format": "date-time"},
            "reason": string_prop("创建原因", max_length=1000),
        }),
        output_schema=object_schema(properties={"task": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to create a task.")
        due_at = None
        if arguments.get("deadline"):
            due_at = datetime.fromisoformat(arguments["deadline"].replace("Z", "+00:00"))
        row = AgentTask(
            task_id=new_id("task"),
            user_id=context.user_id,
            task_type=arguments["task_type"],
            title=arguments["title"],
            description=arguments.get("reason"),
            status="open",
            priority=arguments.get("priority") or "medium",
            due_at=due_at,
            source="jojo_tool_call",
            metadata_json={"tool": "task.create"},
            created_at=datetime.utcnow(),
            updated_at=datetime.utcnow(),
        )
        context.db.add(row)
        context.db.commit()
        return {
            "result": {"task": self._task(row)},
            "summary": f"已创建职业任务：{row.title}",
        }

    def _task(self, row: AgentTask) -> Dict[str, Any]:
        return {
            "task_id": row.task_id,
            "task_type": row.task_type,
            "title": row.title,
            "status": row.status,
            "priority": row.priority,
            "due_at": row.due_at.isoformat() if row.due_at else None,
        }


class TaskUpdateTool(TaskCreateTool):
    spec = ToolSpec(
        name="task.update",
        version="1.0.0",
        display_name="更新职业任务",
        description="更新用户已有内部求职任务状态。",
        category="task",
        risk_level=RiskLevel.L1,
        side_effect_level=SideEffectLevel.INTERNAL_WRITE,
        input_schema=object_schema(required=["task_id", "status"], properties={
            "task_id": string_prop("任务 ID"),
            "status": {"type": "string", "enum": ["open", "done", "archived"]},
        }),
        output_schema=object_schema(properties={"task": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to update a task.")
        row = (
            context.db.query(AgentTask)
            .filter(AgentTask.user_id == context.user_id, AgentTask.task_id == arguments["task_id"])
            .first()
        )
        if not row:
            raise ToolExecutionError("Task not found.", error_code="TOOL_RESULT_EMPTY")
        row.status = arguments["status"]
        row.updated_at = datetime.utcnow()
        context.db.commit()
        return {"result": {"task": self._task(row)}, "summary": f"已更新任务状态：{row.status}"}


class ReminderCreateInternalTool(TaskCreateTool):
    spec = ToolSpec(
        name="reminder.create_internal",
        version="1.0.0",
        display_name="创建内部提醒",
        description="在 JobPal 内部创建求职跟进提醒，不写入外部日历。",
        category="reminder",
        risk_level=RiskLevel.L1,
        side_effect_level=SideEffectLevel.INTERNAL_WRITE,
        aliases=["internal_reminder_create"],
        input_schema=object_schema(required=["title"], properties={
            "title": string_prop("提醒标题", max_length=255),
            "remind_at": {"type": "string", "format": "date-time"},
            "notes": string_prop("提醒备注", max_length=1000),
            "related_application_id": string_prop("关联投递记录 client_id", max_length=80),
        }),
        output_schema=object_schema(properties={"reminder": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to create reminders.")
        remind_at = arguments.get("remind_at")
        due_at = datetime.fromisoformat(remind_at.replace("Z", "+00:00")) if remind_at else datetime.utcnow() + timedelta(days=3)
        row = AgentTask(
            task_id=new_id("reminder"),
            user_id=context.user_id,
            task_type="reminder",
            title=arguments["title"],
            description=arguments.get("notes"),
            status="open",
            priority="medium",
            due_at=due_at,
            source="jojo_tool_call",
            metadata_json={
                "tool": "reminder.create_internal",
                "related_application_id": arguments.get("related_application_id"),
            },
            created_at=datetime.utcnow(),
            updated_at=datetime.utcnow(),
        )
        context.db.add(row)
        context.db.commit()
        return {
            "result": {"reminder": self._task(row)},
            "summary": f"已创建内部提醒：{row.title}",
        }


class ApplicationRecordCreateTool(JojoTool):
    spec = ToolSpec(
        name="application.record_create",
        version="1.0.0",
        display_name="创建投递记录",
        description="把用户确认的投递或目标岗位写入 JobPal 投递追踪表。",
        category="application",
        risk_level=RiskLevel.L2,
        side_effect_level=SideEffectLevel.USER_VISIBLE_WRITE,
        requires_approval=True,
        aliases=["application_tracker"],
        input_schema=object_schema(required=["company_name", "position"], properties={
            "company_name": string_prop("公司名称", max_length=255),
            "position": string_prop("职位名称", max_length=255),
            "status": {"type": "string", "enum": ["wishlist", "applied", "interviewing", "offered", "rejected", "accepted", "withdrawn"], "default": "applied"},
            "job_url": string_prop("岗位链接", max_length=1024),
            "location": string_prop("工作地点", max_length=255),
            "salary": string_prop("薪资", max_length=100),
            "notes": string_prop("备注", max_length=2000),
        }),
        output_schema=object_schema(properties={"application": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to create application records.")
        now = datetime.utcnow()
        status = arguments.get("status") or "applied"
        existing_query = context.db.query(UserJob).filter(
            UserJob.user_id == context.user_id,
            UserJob.is_deleted == False,
        )
        if arguments.get("job_url"):
            existing_query = existing_query.filter(UserJob.job_url == arguments["job_url"])
        else:
            existing_query = existing_query.filter(
                UserJob.company_name == arguments["company_name"],
                UserJob.position == arguments["position"],
            )
        row = existing_query.order_by(desc(UserJob.updated_at)).first()
        created = row is None
        if created:
            row = UserJob(
                user_id=context.user_id,
                client_id=new_id("app"),
                company_name=arguments["company_name"],
                position=arguments["position"],
                status=status,
                client_created_at=now,
                client_updated_at=now,
                created_at=now,
                updated_at=now,
            )
            self._assign_sqlite_pk(context, row, UserJob)
            context.db.add(row)
        row.company_name = arguments["company_name"]
        row.position = arguments["position"]
        row.status = status
        row.salary = arguments.get("salary") or row.salary
        row.location = arguments.get("location") or row.location
        row.notes = arguments.get("notes") or row.notes
        row.job_url = arguments.get("job_url") or row.job_url
        if status == "applied" and not row.application_date:
            row.application_date = now
        row.status_updated_at = now
        row.client_updated_at = now
        row.updated_at = now
        context.db.commit()
        return {
            "result": {
                "application": {
                    "client_id": row.client_id,
                    "company_name": row.company_name,
                    "position": row.position,
                    "status": row.status,
                    "application_date": row.application_date.isoformat() if row.application_date else None,
                    "created": created,
                }
            },
            "summary": f"{'已创建' if created else '已更新'}投递记录：{row.company_name} / {row.position}",
        }


class ApplicationRecordListTool(JojoTool):
    spec = ToolSpec(
        name="application.record_list",
        version="1.0.0",
        display_name="读取投递记录",
        description="读取用户当前投递、收藏、面试和 Offer 状态记录。",
        category="application",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["application_record_list"],
        input_schema=object_schema(properties={
            "status": {"type": "string", "enum": ["wishlist", "applied", "interviewing", "offered", "rejected", "accepted", "withdrawn"]},
            "limit": {"type": "integer", "minimum": 1, "maximum": 50, "default": 20},
        }),
        output_schema=object_schema(properties={"applications": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            return {"result": {"applications": []}, "summary": "未连接数据库，无法读取投递记录。"}
        query = context.db.query(UserJob).filter(UserJob.user_id == context.user_id, UserJob.is_deleted == False)
        if arguments.get("status"):
            query = query.filter(UserJob.status == arguments["status"])
        rows = query.order_by(desc(UserJob.status_updated_at), desc(UserJob.updated_at)).limit(arguments.get("limit") or 20).all()
        return {
            "result": {"applications": [self._application(row) for row in rows]},
            "summary": f"读取到 {len(rows)} 条投递记录。",
        }

    def _application(self, row: UserJob) -> Dict[str, Any]:
        return {
            "client_id": row.client_id,
            "company_name": row.company_name,
            "position": row.position,
            "status": row.status,
            "salary": row.salary,
            "location": row.location,
            "job_url": row.job_url,
            "notes": truncate(row.notes, 500),
            "application_date": row.application_date.isoformat() if row.application_date else None,
            "status_updated_at": row.status_updated_at.isoformat() if row.status_updated_at else None,
        }


class ApplicationRecordUpdateTool(ApplicationRecordListTool):
    spec = ToolSpec(
        name="application.record_update",
        version="1.0.0",
        display_name="更新投递记录",
        description="更新用户已有投递记录的状态、备注或关联简历。",
        category="application",
        risk_level=RiskLevel.L2,
        side_effect_level=SideEffectLevel.USER_VISIBLE_WRITE,
        requires_approval=True,
        aliases=["application_record_update"],
        input_schema=object_schema(required=["client_id"], properties={
            "client_id": string_prop("投递记录 client_id"),
            "status": {"type": "string", "enum": ["wishlist", "applied", "interviewing", "offered", "rejected", "accepted", "withdrawn"]},
            "notes": string_prop("备注", max_length=2000),
            "selected_resume_id": string_prop("关联简历 ID", max_length=80),
        }),
        output_schema=object_schema(properties={"application": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to update application records.")
        row = (
            context.db.query(UserJob)
            .filter(UserJob.user_id == context.user_id, UserJob.client_id == arguments["client_id"], UserJob.is_deleted == False)
            .first()
        )
        if not row:
            raise ToolExecutionError("Application record not found.", error_code="TOOL_RESULT_EMPTY")
        now = datetime.utcnow()
        if arguments.get("status"):
            row.status = arguments["status"]
            row.status_updated_at = now
            if row.status == "applied" and not row.application_date:
                row.application_date = now
        if "notes" in arguments:
            row.notes = arguments.get("notes")
        if arguments.get("selected_resume_id"):
            row.selected_resume_id = arguments["selected_resume_id"]
        row.client_updated_at = now
        row.updated_at = now
        context.db.commit()
        return {"result": {"application": self._application(row)}, "summary": f"已更新投递记录：{row.company_name} / {row.position}"}


class MemoryCandidateCreateTool(JojoTool):
    spec = ToolSpec(
        name="memory.candidate_create",
        version="1.0.0",
        display_name="创建候选记忆",
        description="把工具结果或对话中值得保留的信息写成待确认 Jojo 记忆候选。",
        category="memory",
        risk_level=RiskLevel.L1,
        side_effect_level=SideEffectLevel.INTERNAL_WRITE,
        aliases=["memory_writer"],
        input_schema=object_schema(required=["content"], properties={
            "content": string_prop("候选记忆内容", max_length=2000),
            "memory_type": string_prop("记忆类型", default="explicit"),
            "key": string_prop("记忆 key", default="note"),
            "confidence": {"type": "number", "minimum": 0, "maximum": 1, "default": 0.65},
            "source": string_prop("来源", default="jojo_tool_call"),
        }),
        output_schema=object_schema(properties={"memory_candidates": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to create memory candidates.")
        suggestion = {
            "memory_type": arguments.get("memory_type") or "explicit",
            "key": arguments.get("key") or "note",
            "value": arguments["content"],
            "confidence": arguments.get("confidence") or 0.65,
            "source": arguments.get("source") or "jojo_tool_call",
            "decision_reason": "由工具调用生成的候选记忆。",
        }
        written, candidates, blocked = MemoryService(context.db).persist_memory_decisions(context.user, [suggestion])
        return {
            "result": {"written_memories": written, "memory_candidates": candidates, "blocked_memories": blocked},
            "summary": f"已生成 {len(candidates)} 条候选记忆，自动写入 {len(written)} 条。",
        }


class EmailDraftCreateTool(JojoTool):
    spec = ToolSpec(
        name="email.draft_create",
        version="1.0.0",
        display_name="生成邮件草稿",
        description="生成求职/跟进邮件草稿；不会自动发送邮件。",
        category="email",
        risk_level=RiskLevel.L2,
        side_effect_level=SideEffectLevel.USER_VISIBLE_WRITE,
        requires_approval=True,
        aliases=["email_draft"],
        input_schema=object_schema(required=["subject", "body"], properties={
            "subject": string_prop("邮件主题", max_length=255),
            "body": string_prop("邮件正文", max_length=6000),
            "recipient": string_prop("收件人", max_length=255),
            "purpose": string_prop("用途", max_length=500),
        }),
        output_schema=object_schema(properties={"draft": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        draft = {
            "subject": arguments["subject"],
            "body": arguments["body"],
            "recipient": arguments.get("recipient"),
            "purpose": arguments.get("purpose"),
            "send_status": "not_sent",
        }
        artifact = None
        if context.db:
            row = self._create_artifact(
                context,
                artifact_type="email_draft",
                title=arguments["subject"],
                payload=draft,
            )
            artifact = self._artifact_payload(row)
        return {
            "result": {
                "draft": draft,
                "artifact": artifact,
            },
            "summary": "已生成并保存邮件草稿，尚未发送。" if artifact else "已生成邮件草稿，尚未发送。",
        }


class CalendarReminderCreateTool(JojoTool):
    spec = ToolSpec(
        name="calendar.reminder_create",
        version="1.0.0",
        display_name="创建提醒建议",
        description="生成求职跟进提醒；第一版不直接写入外部日历。",
        category="calendar",
        risk_level=RiskLevel.L3,
        side_effect_level=SideEffectLevel.EXTERNAL_SIDE_EFFECT,
        requires_approval=True,
        aliases=["calendar_reminder"],
        input_schema=object_schema(required=["title"], properties={
            "title": string_prop("提醒标题", max_length=255),
            "remind_at": {"type": "string", "format": "date-time"},
            "notes": string_prop("提醒备注", max_length=1000),
        }),
        output_schema=object_schema(properties={"reminder": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        remind_at = arguments.get("remind_at")
        if not remind_at:
            remind_at = (datetime.utcnow() + timedelta(days=3)).isoformat()
        internal_reminder = None
        if context.db:
            row = AgentTask(
                task_id=new_id("reminder"),
                user_id=context.user_id,
                task_type="reminder",
                title=arguments["title"],
                description=arguments.get("notes"),
                status="open",
                priority="medium",
                due_at=datetime.fromisoformat(remind_at.replace("Z", "+00:00")),
                source="jojo_tool_call",
                metadata_json={"tool": "calendar.reminder_create", "external_calendar_written": False},
                created_at=datetime.utcnow(),
                updated_at=datetime.utcnow(),
            )
            context.db.add(row)
            context.db.commit()
            internal_reminder = {
                "task_id": row.task_id,
                "title": row.title,
                "due_at": row.due_at.isoformat() if row.due_at else None,
            }
        return {
            "result": {
                "reminder": {
                    "title": arguments["title"],
                    "remind_at": remind_at,
                    "notes": arguments.get("notes"),
                    "external_calendar_written": False,
                    "internal_reminder": internal_reminder,
                }
            },
            "summary": "已保存内部提醒，第一版未写入外部日历。" if internal_reminder else "已生成提醒建议，第一版未写入外部日历。",
        }


class InterviewRecordCreateTool(JojoTool):
    spec = ToolSpec(
        name="interview.record_create",
        version="1.0.0",
        display_name="创建面试记录",
        description="记录用户确认的面试安排。",
        category="interview",
        risk_level=RiskLevel.L2,
        side_effect_level=SideEffectLevel.USER_VISIBLE_WRITE,
        requires_approval=True,
        aliases=["interview_record_create"],
        input_schema=object_schema(required=["company_name", "interview_type", "interview_date"], properties={
            "company_name": string_prop("公司名称", max_length=255),
            "job_title": string_prop("岗位名称", max_length=255),
            "job_client_id": string_prop("关联投递记录 client_id", max_length=80),
            "interview_type": {"type": "string", "enum": ["phone", "video", "onsite", "ability", "culture", "other"]},
            "interview_date": {"type": "string", "format": "date-time"},
            "start_time": string_prop("开始时间 HH:mm", max_length=20),
            "end_time": string_prop("结束时间 HH:mm", max_length=20),
            "location": string_prop("地点或会议链接", max_length=500),
            "notes": string_prop("备注", max_length=2000),
        }),
        output_schema=object_schema(properties={"interview": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to create interview records.")
        now = datetime.utcnow()
        row = UserInterview(
            user_id=context.user_id,
            client_id=new_id("interview"),
            job_client_id=arguments.get("job_client_id") or "jojo_manual",
            company_name=arguments["company_name"],
            job_title=arguments.get("job_title"),
            interview_type="ability" if arguments.get("interview_type") == "other" else arguments["interview_type"],
            custom_type_name="other" if arguments.get("interview_type") == "other" else None,
            interview_date=datetime.fromisoformat(arguments["interview_date"].replace("Z", "+00:00")),
            start_time=arguments.get("start_time"),
            end_time=arguments.get("end_time"),
            location=arguments.get("location"),
            notes=arguments.get("notes"),
            status="scheduled",
            result="none",
            is_added_to_calendar=False,
            is_deleted=False,
            client_created_at=now,
            client_updated_at=now,
            created_at=now,
            updated_at=now,
        )
        self._assign_sqlite_pk(context, row, UserInterview)
        context.db.add(row)
        context.db.commit()
        return {"result": {"interview": self._interview(row)}, "summary": f"已创建面试记录：{row.company_name}"}

    def _interview(self, row: UserInterview) -> Dict[str, Any]:
        return {
            "client_id": row.client_id,
            "job_client_id": row.job_client_id,
            "company_name": row.company_name,
            "job_title": row.job_title,
            "interview_type": row.interview_type,
            "interview_date": row.interview_date.isoformat() if row.interview_date else None,
            "start_time": row.start_time,
            "end_time": row.end_time,
            "location": row.location,
            "status": row.status,
            "result": row.result,
            "feedback": truncate(row.feedback, 500),
        }


class InterviewRecordUpdateTool(InterviewRecordCreateTool):
    spec = ToolSpec(
        name="interview.record_update",
        version="1.0.0",
        display_name="更新面试记录",
        description="更新已有面试记录的时间、状态、结果或反馈。",
        category="interview",
        risk_level=RiskLevel.L2,
        side_effect_level=SideEffectLevel.USER_VISIBLE_WRITE,
        requires_approval=True,
        aliases=["interview_record_update"],
        input_schema=object_schema(required=["client_id"], properties={
            "client_id": string_prop("面试记录 client_id"),
            "interview_date": {"type": "string", "format": "date-time"},
            "status": {"type": "string", "enum": ["scheduled", "completed", "canceled", "rescheduled"]},
            "result": {"type": "string", "enum": ["none", "pending", "success", "failure"]},
            "feedback": string_prop("面试反馈", max_length=4000),
            "notes": string_prop("备注", max_length=2000),
        }),
        output_schema=object_schema(properties={"interview": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            raise ToolExecutionError("Database session is required to update interview records.")
        row = (
            context.db.query(UserInterview)
            .filter(UserInterview.user_id == context.user_id, UserInterview.client_id == arguments["client_id"], UserInterview.is_deleted == False)
            .first()
        )
        if not row:
            raise ToolExecutionError("Interview record not found.", error_code="TOOL_RESULT_EMPTY")
        if arguments.get("interview_date"):
            row.interview_date = datetime.fromisoformat(arguments["interview_date"].replace("Z", "+00:00"))
        if arguments.get("status"):
            row.status = arguments["status"]
        if arguments.get("result"):
            row.result = arguments["result"]
        if "feedback" in arguments:
            row.feedback = arguments.get("feedback")
        if "notes" in arguments:
            row.notes = arguments.get("notes")
        row.client_updated_at = datetime.utcnow()
        row.updated_at = datetime.utcnow()
        context.db.commit()
        return {"result": {"interview": self._interview(row)}, "summary": f"已更新面试记录：{row.company_name}"}


class OfferAnalyzeTool(JojoTool):
    spec = ToolSpec(
        name="offer.analyze",
        version="1.0.0",
        display_name="Offer 分析",
        description="从薪资、成长、平台、团队和风险维度比较 Offer。",
        category="offer",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["offer_analyzer"],
        input_schema=object_schema(properties={"offer_text": string_prop("Offer 信息", max_length=6000)}),
        output_schema=object_schema(properties={"dimensions": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        return {
            "result": {
                "dimensions": ["薪资", "成长", "平台", "技术方向", "稳定性", "城市/生活"],
                "missing_info": ["薪资结构", "城市", "团队方向", "试用期", "违约条款"],
                "offer_text_preview": truncate(arguments.get("offer_text"), 500),
            },
            "summary": "已生成 Offer 分析维度和缺失信息清单。",
        }


class RAGRetrieveTool(JojoTool):
    spec = ToolSpec(
        name="rag.retrieve",
        version="1.0.0",
        display_name="Jojo RAG 检索",
        description="按意图检索岗位库、公司库、校招时间线、面经、简历模板、行业知识、用户私有材料、Jojo 记忆和任务状态，并返回可引用证据。",
        category="knowledge",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["rag_retriever", "rag_retrieve", "rag.search", "rag_search"],
        input_schema=object_schema(properties={
            "query": string_prop("检索问题或用户目标", max_length=1000),
            "intent": string_prop("Jojo 意图，例如 career_planning / jd_matching / interview_prep", default="general_qa"),
            "knowledge_types": {
                "type": "array",
                "items": {
                    "type": "string",
                    "enum": RAGService.TOOL_KNOWLEDGE_TYPES,
                },
                "maxItems": 12,
            },
            "limit": {"type": "integer", "minimum": 1, "maximum": 20, "default": 8},
            "context_budget_chars": {"type": "integer", "minimum": 1200, "maximum": 20000, "default": 6000},
        }),
        output_schema=object_schema(properties={
            "items": {"type": "array"},
            "citations": {"type": "array"},
            "retrieval_plan": {"type": "array"},
        }),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if not context.db:
            return {
                "result": {
                    "query": arguments.get("query") or "",
                    "items": [],
                    "citations": [],
                    "retrieval_plan": [],
                    "warnings": ["未连接数据库，无法执行 RAG 检索。"],
                },
                "summary": "未连接数据库，无法执行 RAG 检索。",
                "warnings": ["未连接数据库，无法执行 RAG 检索。"],
            }
        query = arguments.get("query") or getattr(context.request, "message", "") or ""
        intent = arguments.get("intent") or "general_qa"
        payload = RAGService(context.db).retrieve(
            query_text=query,
            intent=intent,
            context=context.agent_context,
            user=context.user,
            knowledge_types=arguments.get("knowledge_types"),
            limit=arguments.get("limit") or 8,
            context_budget_chars=arguments.get("context_budget_chars"),
        )
        return {
            "result": payload,
            "sources": payload.get("citations") or [],
            "summary": f"RAG 检索到 {len(payload.get('items') or [])} 条证据，覆盖 {len(payload.get('knowledge_types') or [])} 类知识。",
            "warnings": payload.get("warnings") or [],
            "metadata": {
                "knowledge_types": payload.get("knowledge_types"),
                "acl": (payload.get("metadata") or {}).get("acl"),
            },
        }


class KnowledgeRetrieveTool(JojoTool):
    spec = ToolSpec(
        name="knowledge.retrieve",
        version="1.0.0",
        display_name="知识检索",
        description="兼容旧 Planner 的知识检索工具；内部复用 Jojo RAG 检索。",
        category="knowledge",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["knowledge_retriever"],
        input_schema=object_schema(properties={
            "query": string_prop("检索问题"),
            "intent": string_prop("意图", default="general_qa"),
            "knowledge_types": {"type": "array", "items": {"type": "string", "enum": RAGService.TOOL_KNOWLEDGE_TYPES}, "maxItems": 12},
            "limit": {"type": "integer", "minimum": 1, "maximum": 20, "default": 8},
            "context_budget_chars": {"type": "integer", "minimum": 1200, "maximum": 20000, "default": 6000},
        }),
        output_schema=object_schema(properties={"items": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        if context.db:
            return RAGRetrieveTool(ai_service=self.ai_service).execute(arguments, context)
        items = [
            item for item in context.evidence
            if item.get("source_type") in {"career_knowledge", "knowledge", "skill_knowledge", "interview_experience", "resume_template"}
        ]
        if not items:
            items = [{
                "title": "JobPal 求职方法论",
                "content": "求职建议必须具体、可执行，并标注不确定信息。",
                "source_type": "career_knowledge",
                "source_id": arguments.get("intent") or "general_qa",
            }]
        return {"result": {"items": items[:8], "citations": []}, "summary": f"检索到 {len(items[:8])} 条知识片段。"}


class ReflectionWriteTool(JojoTool):
    spec = ToolSpec(
        name="reflection.write",
        version="1.0.0",
        display_name="生成复盘",
        description="生成并保存投递、面试或求职策略复盘事件；不直接写长期记忆。",
        category="reflection",
        risk_level=RiskLevel.L1,
        side_effect_level=SideEffectLevel.INTERNAL_WRITE,
        aliases=["reflection_writer"],
        input_schema=object_schema(properties={"topic": string_prop("复盘主题"), "facts": string_prop("事实材料", max_length=6000)}),
        output_schema=object_schema(properties={"reflection": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        topic = arguments.get("topic") or "求职进展"
        facts = arguments.get("facts") or getattr(context.request, "message", "") or ""
        reflection = self._build_reflection(topic, facts)
        event_payload = None
        next_task = None
        if context.db and context.user_id:
            event_result = MemoryService(context.db).record_event(
                context.user,
                {
                    "event_type": "reflection_written",
                    "session_id": context.session_id,
                    "correlation_id": context.conversation_id or context.session_id,
                    "subject_type": "reflection",
                    "subject_id": new_id("reflection"),
                    "source": "jojo_tool_call",
                    "text": reflection["summary"],
                    "payload": {
                        "topic": topic,
                        "facts_preview": truncate(facts, 800),
                        "wins": reflection["wins"],
                        "risks": reflection["risks"],
                        "next_actions": reflection["next_actions"],
                    },
                    "importance": 0.78,
                },
                promote=False,
            )
            event_payload = event_result.get("event")
            next_task = self._create_reflection_task(context, topic, reflection)
        return {
            "result": {
                "reflection": {
                    **reflection,
                    "event": event_payload,
                    "next_task": next_task,
                }
            },
            "summary": f"已生成并保存 {topic} 复盘。" if event_payload else f"已生成 {topic} 复盘草稿。",
        }

    def _build_reflection(self, topic: str, facts: str) -> Dict[str, Any]:
        text = facts or ""
        wins = []
        risks = []
        next_actions = []
        if any(word in text for word in ["面试", "interview"]):
            wins.append("已经进入可验证能力的面试环节。")
            next_actions.append("把面试问题按 JD 技能、项目深挖、行为题三类整理。")
            next_actions.append("面试后 24 小时内记录被追问的问题和没答好的点。")
        if any(word in text for word in ["投递", "已投", "申请", "applied"]):
            wins.append("已经产生真实投递样本，可以开始看转化率。")
            next_actions.append("按岗位类型统计投递后是否有回复，低回复方向先改简历再扩投。")
        if any(word in text for word in ["拒", "失败", "没过", "挂", "failure", "rejected"]):
            risks.append("已有负向结果，需要区分是岗位不匹配、简历表达不足还是面试表现问题。")
            next_actions.append("把失败原因转成一条具体修改任务，而不是只扩大投递量。")
        if any(word in text for word in ["简历", "resume"]):
            next_actions.append("把本次反馈同步到目标岗位简历版本，保留原始简历不覆盖。")
        if not wins:
            wins.append("已有新的求职事实可用于校准 Jojo 的下一步建议。")
        if not risks:
            risks.append("需要继续补充真实反馈数据，避免只根据单次对话过度推断。")
        if not next_actions:
            next_actions = ["更新岗位短名单", "复盘简历响应率", "准备下一轮面试材料"]
        return {
            "topic": topic,
            "summary": f"{topic}复盘：{truncate(text, 360) or '暂无事实材料，先生成轻量复盘框架。'}",
            "wins": wins[:4],
            "risks": risks[:4],
            "next_actions": next_actions[:5],
            "facts_preview": truncate(text, 500),
        }

    def _create_reflection_task(
        self,
        context: ToolExecutionContext,
        topic: str,
        reflection: Dict[str, Any],
    ) -> Optional[Dict[str, Any]]:
        action = (reflection.get("next_actions") or ["更新下一步求职计划"])[0]
        row = AgentTask(
            task_id=new_id("task"),
            user_id=context.user_id,
            task_type="reflection",
            title=f"落实复盘动作：{topic}",
            description=action,
            status="open",
            priority="medium",
            due_at=datetime.utcnow() + timedelta(days=2),
            source="jojo_reflection",
            metadata_json={"tool": "reflection.write", "reflection": reflection},
            created_at=datetime.utcnow(),
            updated_at=datetime.utcnow(),
        )
        context.db.add(row)
        context.db.commit()
        return {
            "task_id": row.task_id,
            "title": row.title,
            "description": row.description,
            "status": row.status,
            "due_at": row.due_at.isoformat() if row.due_at else None,
        }


class MCPCallRemoteTool(JojoTool):
    spec = ToolSpec(
        name="mcp.call_remote_tool",
        version="0.1.0",
        display_name="调用外部 MCP 工具",
        description="预留的外部 MCP 工具调用入口；当前默认禁用。",
        category="mcp",
        status=ToolStatus.DISABLED,
        risk_level=RiskLevel.L3,
        side_effect_level=SideEffectLevel.EXTERNAL_SIDE_EFFECT,
        requires_approval=True,
        input_schema=object_schema(required=["server", "tool_name"], properties={
            "server": string_prop("MCP server 名称", max_length=128),
            "tool_name": string_prop("远程工具名", max_length=128),
            "arguments": {"type": "object"},
        }),
        output_schema=object_schema(properties={"remote_result": {"type": "object"}}),
        model_visible=False,
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        raise ToolExecutionError("MCP remote tool calls are not enabled yet.", error_code="TOOL_DISABLED")


def build_default_registry(ai_service: Optional[AIService] = None) -> ToolRegistry:
    tool_classes = [
        MemoryReadTool,
        ResumeParseTool,
        JDParseTool,
        JobSearchTool,
        JobMatchScoreTool,
        SkillExtractTool,
        SkillGapAnalyzeTool,
        ResumeOptimizeSuggestionsTool,
        ResumeVersionCreateTool,
        CompanySearchTool,
        CompanyResearchTool,
        InterviewQuestionGenerateTool,
        CareerPlanTool,
        TaskCreateTool,
        TaskUpdateTool,
        ReminderCreateInternalTool,
        ApplicationRecordCreateTool,
        ApplicationRecordListTool,
        ApplicationRecordUpdateTool,
        MemoryCandidateCreateTool,
        EmailDraftCreateTool,
        CalendarReminderCreateTool,
        InterviewRecordCreateTool,
        InterviewRecordUpdateTool,
        OfferAnalyzeTool,
        RAGRetrieveTool,
        KnowledgeRetrieveTool,
        ReflectionWriteTool,
        JobApplicationLinkExtractTool,
        JobSaveTool,
        MCPCallRemoteTool,
    ]
    return ToolRegistry(tool(ai_service=ai_service) for tool in tool_classes)
