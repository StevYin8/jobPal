"""Real tool executor for jojo agent."""
from typing import Any, Dict, List, Optional

from app.schemas.chat import ChatRequest
from app.services.agent.tool_calling.builtin_tools import build_default_registry
from app.services.agent.tool_calling.router import ToolRouter
from app.services.agent.tool_calling.schemas import ToolCallStatus, ToolExecutionContext, ToolExecutionResult
from app.services.agent.tool_calling.tracing import ToolTraceStore
from app.services.agent.utils import (
    extract_keywords,
    extract_primary_resume_text,
    extract_selected_job,
    job_to_jd_text,
    listify,
    truncate,
)
from app.services.ai_service import AIService, AIServiceError


class ToolService:
    def __init__(self, ai_service: Optional[AIService] = None):
        self.ai_service = ai_service or AIService()
        self.registry = build_default_registry(ai_service=self.ai_service)

    class _FallbackUser:
        def __init__(self, user_id: Any):
            self.id = user_id or "anonymous"

    def run_tools(
        self,
        intent: str,
        request: ChatRequest,
        context: Dict[str, Any],
        evidence: List[Dict[str, Any]],
        user: Any = None,
        db: Any = None,
    ) -> List[Dict[str, Any]]:
        return self._run_tool_calling_engine(intent, request, context, evidence, user=user, db=db)

    def _run_tool_calling_engine(
        self,
        intent: str,
        request: ChatRequest,
        context: Dict[str, Any],
        evidence: List[Dict[str, Any]],
        user: Any = None,
        db: Any = None,
    ) -> List[Dict[str, Any]]:
        runtime_context = ToolExecutionContext(
            user=user or self._FallbackUser(getattr(request, "user_id", None)),
            db=db,
            request=request,
            agent_context=context,
            evidence=evidence,
            conversation_id=(request.agent_options or {}).get("conversation_id") if request.agent_options else None,
            planner_run_id=(request.agent_options or {}).get("planner_run_id") if request.agent_options else None,
            session_id=getattr(request, "user_id", None),
        )
        router = ToolRouter(
            registry=self.registry,
            trace_store=ToolTraceStore(db),
        )
        tool_requests = self._tool_requests_for_intent(intent, request, context, evidence)
        results = []
        for tool_request in tool_requests:
            result = router.handle_tool_call(runtime_context, tool_request)
            results.append(self._legacy_tool_result(result, tool_request))
        return results

    def _tool_requests_for_intent(
        self,
        intent: str,
        request: ChatRequest,
        context: Dict[str, Any],
        evidence: List[Dict[str, Any]],
    ) -> List[Dict[str, Any]]:
        calls: List[Dict[str, Any]] = []
        if intent in {"job_search", "job_recommendation", "career_planning", "jd_matching", "interview_prep"}:
            calls.append({
                "tool_name": "job.search",
                "arguments": {"query": request.message or "目标岗位", "limit": 6},
            })
        if intent in {"jd_matching", "resume_diagnosis", "interview_prep"}:
            calls.append({"tool_name": "jd.parse", "arguments": {}})
        if intent in {"jd_matching", "resume_diagnosis"}:
            calls.append({"tool_name": "job.match_score", "arguments": {}})
        if intent in {"jd_matching", "resume_diagnosis", "career_planning"}:
            calls.append({
                "tool_name": "skill.gap_analyze",
                "arguments": {"target_text": request.message or ""},
            })
        if intent == "resume_diagnosis":
            calls.append({
                "tool_name": "resume.optimize_suggestions",
                "arguments": {"instruction": request.message or ""},
            })
        if intent in {"interview_prep", "star_answer"}:
            calls.append({"tool_name": "interview.question_generate", "arguments": {}})
        if intent == "career_planning":
            calls.append({
                "tool_name": "career.plan",
                "arguments": {"candidate_roles": self._candidate_roles_from_evidence(evidence)},
            })
        if intent == "offer_analysis":
            calls.append({
                "tool_name": "offer.analyze",
                "arguments": {"offer_text": request.message or ""},
            })
        return calls

    def _candidate_roles_from_evidence(self, evidence: List[Dict[str, Any]]) -> List[str]:
        roles = []
        for item in evidence[:4]:
            title = (item.get("title") or "").split(" - ", 1)[-1]
            if title and title not in roles:
                roles.append(title)
        return roles

    def _legacy_tool_result(self, result: ToolExecutionResult, request: Dict[str, Any]) -> Dict[str, Any]:
        legacy_name = self._legacy_name(result.tool_name)
        output = self._legacy_output(result)
        status = self._legacy_status(result, output)
        error = None
        if result.error:
            error = result.error.get("message") or result.error.get("error_code")
        elif status == "skipped" and result.warnings:
            error = "；".join(result.warnings)
        return {
            "tool_name": legacy_name,
            "canonical_tool_name": result.tool_name,
            "tool_call_id": result.tool_call_id,
            "input": request.get("arguments") or {},
            "output": output,
            "status": status,
            "error": error,
            "summary": result.summary,
            "warnings": result.warnings,
            "result": result.to_dict(),
        }

    def _legacy_output(self, result: ToolExecutionResult) -> Dict[str, Any]:
        if result.tool_name == "job.search":
            return {"matched_jobs": (result.result or {}).get("matched_jobs") or []}
        if result.tool_name == "jd.parse":
            return result.result or {}
        if result.tool_name == "job.match_score":
            return result.result or {}
        if result.tool_name == "skill.gap_analyze":
            return result.result or {}
        if result.tool_name == "resume.optimize_suggestions":
            return result.result or {}
        if result.tool_name == "interview.question_generate":
            return result.result or {}
        if result.tool_name == "career.plan":
            return result.result or {}
        if result.tool_name == "offer.analyze":
            return result.result or {}
        return result.result or {}

    def _legacy_status(self, result: ToolExecutionResult, output: Dict[str, Any]) -> str:
        if result.status == ToolCallStatus.SUCCEEDED:
            if output.get("missing") or output.get("optimized_resume") is None and "optimized_resume" in output:
                return "skipped"
            return "success"
        if result.status == ToolCallStatus.PENDING_APPROVAL:
            return "pending_approval"
        if result.status == ToolCallStatus.QUEUED:
            return "queued"
        return "failed"

    def _legacy_name(self, canonical_name: str) -> str:
        return {
            "memory.read": "memory_reader",
            "resume.parse": "resume_parser",
            "jd.parse": "jd_parser",
            "job.search": "job_search",
            "job.match_score": "resume_jd_matcher",
            "skill.gap_analyze": "skill_gap_analyzer",
            "resume.optimize_suggestions": "resume_rewriter",
            "company.search": "company_search",
            "interview.question_generate": "interview_question_generator",
            "career.plan": "career_path_planner",
            "application.record_create": "application_tracker",
            "memory.candidate_create": "memory_writer",
            "email.draft_create": "email_draft",
            "calendar.reminder_create": "calendar_reminder",
            "offer.analyze": "offer_analyzer",
            "knowledge.retrieve": "rag_retriever",
            "reflection.write": "reflection_writer",
        }.get(canonical_name, canonical_name)

    def run_legacy_tools(self, intent: str, request: ChatRequest, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        tools = []
        if intent in {"job_search", "job_recommendation", "career_planning", "jd_matching", "interview_prep"}:
            tools.append(self._job_search_tool(evidence))
        if intent in {"jd_matching", "resume_diagnosis", "interview_prep"}:
            tools.append(self._jd_parser_tool(context, evidence))
        if intent in {"jd_matching", "resume_diagnosis"}:
            tools.append(self._resume_jd_matcher_tool(context, evidence))
        if intent in {"jd_matching", "resume_diagnosis", "career_planning"}:
            tools.append(self._skill_gap_tool(request, context, evidence))
        if intent == "resume_diagnosis":
            tools.append(self._resume_rewriter_tool(request, context, evidence))
        if intent in {"interview_prep", "star_answer"}:
            tools.append(self._interview_tool(context, evidence))
        if intent == "career_planning":
            tools.append(self._career_plan_tool(context, evidence))
        if intent == "offer_analysis":
            tools.append(self._offer_tool(request, context))
        return tools

    def _job_search_tool(self, evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        return {
            "tool_name": "job_search",
            "input": {"source": "jobs + saved_jobs", "limit": 6},
            "output": {
                "matched_jobs": [
                    {
                        "source_id": item["source_id"],
                        "title": item["title"],
                        "score": item["relevance_score"],
                        "company": item["metadata"].get("company"),
                    }
                    for item in evidence
                    if item["source_type"] == "job_description"
                ]
            },
            "status": "success",
            "error": None,
        }

    def _jd_parser_tool(self, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        selected_job = extract_selected_job(context)
        jd_text = job_to_jd_text(selected_job)
        if not jd_text and evidence:
            jd_text = evidence[0].get("content") or ""
        if len(jd_text.strip()) < 80:
            return {
                "tool_name": "jd_parser",
                "input": {"has_jd": bool(jd_text), "jd_len": len(jd_text)},
                "output": {"parsed": None, "missing": ["target_jd_text"]},
                "status": "skipped",
                "error": "缺少足够完整的 JD 文本，无法真实解析。",
            }
        try:
            result, usage = self.ai_service.parse_jd(jd_text=jd_text[:6000], source="agent_tool_executor")
            return {
                "tool_name": "jd_parser",
                "input": {"jd_len": len(jd_text)},
                "output": {"parsed": result, "usage": usage},
                "status": "success",
                "error": None,
            }
        except AIServiceError as exc:
            return {
                "tool_name": "jd_parser",
                "input": {"jd_len": len(jd_text)},
                "output": {},
                "status": "failed",
                "error": exc.message,
            }

    def _resume_jd_matcher_tool(self, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        resume_text = extract_primary_resume_text(context)
        selected_job = extract_selected_job(context)
        jd_text = job_to_jd_text(selected_job)
        if not jd_text and evidence:
            jd_text = evidence[0].get("content") or ""
        job_title = selected_job.get("title") or selected_job.get("position")
        company_name = selected_job.get("company")
        location = selected_job.get("city") or selected_job.get("location")
        salary = selected_job.get("salary")

        if len(resume_text.strip()) < 80:
            return {
                "tool_name": "resume_jd_matcher",
                "input": {"resume_len": len(resume_text), "jd_len": len(jd_text)},
                "output": {"match": None, "missing": ["resume_text"]},
                "status": "skipped",
                "error": "缺少可读取的简历正文，无法进行真实简历-JD匹配。",
            }
        try:
            if len(jd_text.strip()) >= 80:
                result, usage = self.ai_service.match_jd(
                    resume_text=resume_text[:8000],
                    jd_text=jd_text[:6000],
                    job_title=job_title,
                    output_language="zh",
                )
            else:
                result, usage = self.ai_service.match_jd_infer(
                    resume_text=resume_text[:8000],
                    job_title=job_title,
                    company_name=company_name,
                    location=str(location) if location else None,
                    salary=salary,
                    output_language="zh",
                )
            return {
                "tool_name": "resume_jd_matcher",
                "input": {"resume_len": len(resume_text), "jd_len": len(jd_text), "job_title": job_title},
                "output": {"match": result, "usage": usage},
                "status": "success",
                "error": None,
            }
        except AIServiceError as exc:
            return {
                "tool_name": "resume_jd_matcher",
                "input": {"resume_len": len(resume_text), "jd_len": len(jd_text), "job_title": job_title},
                "output": {},
                "status": "failed",
                "error": exc.message,
            }

    def _skill_gap_tool(self, request: ChatRequest, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        profile = context.get("account_profile") or {}
        summary_profile = (context.get("context_summary") or {}).get("profile") or {}
        known_skills = set()
        for source in [profile.get("skills"), summary_profile.get("skills")]:
            for item in listify(source):
                known_skills.add(str(item).lower())
        required_skills = set()
        for item in evidence:
            for skill in listify((item.get("metadata") or {}).get("skills")):
                required_skills.add(str(skill).lower())
        if not required_skills:
            required_skills.update(extract_keywords(request.message, 10))
        gaps = sorted(skill for skill in required_skills if skill and skill not in known_skills)[:10]
        matches = sorted(skill for skill in required_skills if skill and skill in known_skills)[:10]
        return {
            "tool_name": "skill_gap_analyzer",
            "input": {"known_skills_count": len(known_skills), "required_skills_count": len(required_skills)},
            "output": {"matched_skills": matches, "skill_gaps": gaps},
            "status": "success",
            "error": None,
        }

    def _resume_rewriter_tool(self, request: ChatRequest, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        resume_text = extract_primary_resume_text(context)
        selected_job = extract_selected_job(context)
        jd_text = job_to_jd_text(selected_job)
        if not jd_text and evidence:
            jd_text = evidence[0].get("content") or ""
        if len(resume_text.strip()) < 80:
            return {
                "tool_name": "resume_rewriter",
                "input": {"resume_len": len(resume_text), "jd_len": len(jd_text)},
                "output": {"optimized_resume": None, "missing": ["resume_text"]},
                "status": "skipped",
                "error": "缺少可读取的简历正文，无法真实改写。",
            }
        if not any(word in request.message for word in ["改写", "优化", "重写", "生成版本", "直接改"]):
            return {
                "tool_name": "resume_rewriter",
                "input": {"resume_len": len(resume_text), "jd_len": len(jd_text)},
                "output": {"optimized_resume": None, "reason": "用户未明确要求生成改写版本。"},
                "status": "skipped",
                "error": None,
            }
        try:
            result, usage = self.ai_service.optimize_resume(
                resume_text=resume_text[:9000],
                target_job_title=selected_job.get("title") or selected_job.get("position"),
                target_jd_text=jd_text[:6000] if jd_text else None,
                language="zh",
                tone="professional",
            )
            return {
                "tool_name": "resume_rewriter",
                "input": {"resume_len": len(resume_text), "jd_len": len(jd_text)},
                "output": {"optimized_resume": result, "usage": usage},
                "status": "success",
                "error": None,
            }
        except AIServiceError as exc:
            return {
                "tool_name": "resume_rewriter",
                "input": {"resume_len": len(resume_text), "jd_len": len(jd_text)},
                "output": {},
                "status": "failed",
                "error": exc.message,
            }

    def _interview_tool(self, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        target = evidence[0]["title"] if evidence else "目标岗位"
        skills = listify(evidence[0].get("metadata", {}).get("skills"))[:5] if evidence else []
        questions = [
            f"请结合你的项目说明为什么适合 {target}？",
            "你遇到过最复杂的技术问题是什么，如何定位和解决？",
            "如果线上故障影响用户，你会如何止损、排查和复盘？",
        ]
        questions.extend([f"{skill} 在项目里具体怎么用？" for skill in skills[:3]])
        return {
            "tool_name": "interview_question_generator",
            "input": {"target": target},
            "output": {"technical_questions": questions[:6], "seven_day_plan_hint": "按 JD 技能、项目深挖、行为题、反问问题分配练习。"},
            "status": "success",
            "error": None,
        }

    def _career_plan_tool(self, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        roles = []
        for item in evidence[:4]:
            title = item["title"].split(" - ", 1)[-1]
            if title not in roles:
                roles.append(title)
        if not roles:
            roles = ["后端开发", "LLM 应用工程师", "AI Agent 工程师"]
        return {
            "tool_name": "career_path_planner",
            "input": {"candidate_roles": roles[:4]},
            "output": {
                "recommended_paths": [
                    {"role": role, "match_score_hint": max(62, 86 - index * 7)}
                    for index, role in enumerate(roles[:3])
                ],
                "plan_horizon": ["7 天验证方向", "30 天补强技能", "90 天沉淀项目"],
            },
            "status": "success",
            "error": None,
        }

    def _offer_tool(self, request: ChatRequest, context: Dict[str, Any]) -> Dict[str, Any]:
        return {
            "tool_name": "offer_analyzer",
            "input": {"message": truncate(request.message, 500)},
            "output": {
                "dimensions": ["薪资", "成长", "平台", "技术方向", "稳定性", "城市/生活"],
                "missing_info": ["每个 Offer 的薪资结构、城市、团队方向、试用期和违约条款"],
            },
            "status": "success",
            "error": None,
        }
