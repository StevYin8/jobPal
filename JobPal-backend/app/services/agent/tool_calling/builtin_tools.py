"""Built-in Jojo tools backed by existing JobPal services and models."""
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional

from sqlalchemy import String, cast, desc, or_

from app.models.agent import AgentTask
from app.models.job import Job
from app.models.user_sync import UserJob
from app.services.agent.memory_service import MemoryService
from app.services.agent.tool_calling.errors import ToolExecutionError
from app.services.agent.tool_calling.registry import BaseTool, ToolRegistry
from app.services.agent.tool_calling.schemas import RiskLevel, SideEffectLevel, ToolExecutionContext, ToolSpec
from app.services.agent.tool_calling.tracing import new_id
from app.services.agent.utils import (
    extract_keywords,
    extract_primary_resume_text,
    extract_selected_job,
    job_to_jd_text,
    listify,
    truncate,
)
from app.services.ai_service import AIService, AIServiceError
from app.services.job_quality import complete_job_filter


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
        input_schema=object_schema(required=["resume_file_id"], properties={
            "resume_file_id": string_prop("用户上传简历文件 ID，default 表示当前默认简历"),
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
            "limit": {"type": "integer", "minimum": 1, "maximum": 50, "default": 10},
        }),
        output_schema=object_schema(properties={"matched_jobs": {"type": "array"}}),
        cache_enabled=True,
        cache_ttl_seconds=600,
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        limit = arguments.get("limit") or 10
        evidence_jobs = [
            self._job_from_evidence(item)
            for item in context.evidence
            if item.get("source_type") == "job_description"
        ][:limit]
        if evidence_jobs:
            return {
                "result": {"matched_jobs": evidence_jobs},
                "sources": [{"type": "rag_evidence", "count": len(evidence_jobs)}],
                "summary": f"已从当前检索证据中找到 {len(evidence_jobs)} 个候选岗位。",
            }
        if not context.db:
            return {"result": {"matched_jobs": []}, "summary": "未连接岗位库，未找到候选岗位。"}

        query_text = arguments.get("query") or ""
        filters = []
        for keyword in extract_keywords(query_text, 8) or [query_text]:
            pattern = f"%{keyword}%"
            filters.extend([
                Job.title.ilike(pattern),
                Job.company.ilike(pattern),
                Job.description.ilike(pattern),
                Job.search_text.ilike(pattern),
            ])
        query = context.db.query(Job).filter(Job.is_active == True, complete_job_filter())
        if filters:
            query = query.filter(or_(*filters))
        if arguments.get("city"):
            pattern = f"%{arguments['city']}%"
            query = query.filter(cast(Job.city, String).ilike(pattern))
        rows = query.order_by(desc(Job.search_quality_score), desc(Job.pub_date), desc(Job.created_at)).limit(limit).all()
        jobs = [self._job_from_model(row) for row in rows]
        return {
            "result": {"matched_jobs": jobs},
            "sources": [{"type": "jobpal_jobs", "count": len(jobs)}],
            "summary": f"已搜索到 {len(jobs)} 个候选岗位。",
        }

    def _job_from_evidence(self, item: Dict[str, Any]) -> Dict[str, Any]:
        metadata = item.get("metadata") or {}
        return {
            "source_id": item.get("source_id"),
            "title": item.get("title"),
            "score": item.get("relevance_score"),
            "company": metadata.get("company"),
            "city": metadata.get("location"),
            "salary": metadata.get("salary"),
            "skills": metadata.get("skills") or [],
            "url": metadata.get("url"),
        }

    def _job_from_model(self, job: Job) -> Dict[str, Any]:
        return {
            "source_id": str(job.id),
            "job_id": job.id,
            "title": job.title,
            "company": job.company,
            "city": job.city,
            "salary": job.salary_raw,
            "skills": job.skills or [],
            "url": job.url,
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


class ApplicationRecordCreateTool(JojoTool):
    spec = ToolSpec(
        name="application.record_create",
        version="1.0.0",
        display_name="创建投递记录",
        description="把用户确认的投递或目标岗位写入 JobPal 投递追踪表。",
        category="application",
        risk_level=RiskLevel.L1,
        side_effect_level=SideEffectLevel.INTERNAL_WRITE,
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
        row = UserJob(
            user_id=context.user_id,
            client_id=new_id("app"),
            company_name=arguments["company_name"],
            position=arguments["position"],
            status=arguments.get("status") or "applied",
            salary=arguments.get("salary"),
            location=arguments.get("location"),
            notes=arguments.get("notes"),
            job_url=arguments.get("job_url"),
            application_date=now if (arguments.get("status") or "applied") == "applied" else None,
            status_updated_at=now,
            client_created_at=now,
            client_updated_at=now,
            created_at=now,
            updated_at=now,
        )
        context.db.add(row)
        context.db.commit()
        return {
            "result": {
                "application": {
                    "client_id": row.client_id,
                    "company_name": row.company_name,
                    "position": row.position,
                    "status": row.status,
                    "application_date": row.application_date.isoformat() if row.application_date else None,
                }
            },
            "summary": f"已创建投递记录：{row.company_name} / {row.position}",
        }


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
        return {
            "result": {
                "draft": {
                    "subject": arguments["subject"],
                    "body": arguments["body"],
                    "recipient": arguments.get("recipient"),
                    "purpose": arguments.get("purpose"),
                    "send_status": "not_sent",
                }
            },
            "summary": "已生成邮件草稿，尚未发送。",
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
        return {
            "result": {"reminder": {"title": arguments["title"], "remind_at": remind_at, "notes": arguments.get("notes"), "external_calendar_written": False}},
            "summary": "已生成提醒建议，第一版未写入外部日历。",
        }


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


class KnowledgeRetrieveTool(JojoTool):
    spec = ToolSpec(
        name="knowledge.retrieve",
        version="1.0.0",
        display_name="知识检索",
        description="检索 JobPal 求职方法论片段。",
        category="knowledge",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["rag_retriever"],
        input_schema=object_schema(properties={"query": string_prop("检索问题"), "intent": string_prop("意图", default="general")}),
        output_schema=object_schema(properties={"items": {"type": "array"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        items = [
            item for item in context.evidence
            if item.get("source_type") in {"career_knowledge", "knowledge"}
        ]
        if not items:
            items = [{
                "title": "JobPal 求职方法论",
                "content": "求职建议必须具体、可执行，并标注不确定信息。",
                "source_type": "career_knowledge",
                "source_id": arguments.get("intent") or "general",
            }]
        return {"result": {"items": items[:8]}, "summary": f"检索到 {len(items[:8])} 条知识片段。"}


class ReflectionWriteTool(JojoTool):
    spec = ToolSpec(
        name="reflection.write",
        version="1.0.0",
        display_name="生成复盘",
        description="生成投递、面试或求职策略复盘文本，不直接写长期记忆。",
        category="reflection",
        risk_level=RiskLevel.L0,
        side_effect_level=SideEffectLevel.READ_ONLY,
        aliases=["reflection_writer"],
        input_schema=object_schema(properties={"topic": string_prop("复盘主题"), "facts": string_prop("事实材料", max_length=6000)}),
        output_schema=object_schema(properties={"reflection": {"type": "object"}}),
    )

    def execute(self, arguments: Dict[str, Any], context: ToolExecutionContext) -> Dict[str, Any]:
        topic = arguments.get("topic") or "求职进展"
        return {
            "result": {
                "reflection": {
                    "topic": topic,
                    "wins": [],
                    "risks": ["需要继续补充真实反馈数据。"],
                    "next_actions": ["更新岗位短名单", "复盘简历响应率", "准备下一轮面试材料"],
                    "facts_preview": truncate(arguments.get("facts"), 500),
                }
            },
            "summary": f"已生成 {topic} 复盘草稿。",
        }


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
        CompanySearchTool,
        InterviewQuestionGenerateTool,
        CareerPlanTool,
        TaskCreateTool,
        TaskUpdateTool,
        ApplicationRecordCreateTool,
        MemoryCandidateCreateTool,
        EmailDraftCreateTool,
        CalendarReminderCreateTool,
        OfferAnalyzeTool,
        KnowledgeRetrieveTool,
        ReflectionWriteTool,
    ]
    return ToolRegistry(tool(ai_service=ai_service) for tool in tool_classes)
