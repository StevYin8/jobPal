"""Real tool executor for jojo agent."""
from typing import Any, Dict, List, Optional

from app.schemas.chat import ChatRequest
from app.services.agent.rag_service import RAGService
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
    requested_excluded_job_ids,
    requested_excluded_job_signatures,
    requested_recommendation_count,
    truncate,
)
from app.services.ai_service import AIService, AIServiceError
from app.services.job_quality import is_unknown_company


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

    def run_plan_tools(
        self,
        execution_plan: Dict[str, Any],
        request: ChatRequest,
        context: Dict[str, Any],
        evidence: List[Dict[str, Any]],
        existing_results: Optional[List[Dict[str, Any]]] = None,
        user: Any = None,
        db: Any = None,
    ) -> List[Dict[str, Any]]:
        existing_results = existing_results or []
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
        router = ToolRouter(registry=self.registry, trace_store=ToolTraceStore(db))
        already_ran = self._canonical_names_from_results(existing_results)
        results = []
        for step in (execution_plan or {}).get("steps") or []:
            tool_name = step.get("canonical_tool_name") or step.get("tool_name")
            canonical_name = self._canonical_tool_name(tool_name)
            if canonical_name in already_ran:
                continue
            arguments = self._arguments_for_tool(canonical_name, request, context, evidence, existing_results)
            if arguments is None:
                continue
            result = router.handle_tool_call(runtime_context, {"tool_name": canonical_name, "arguments": arguments})
            legacy = self._legacy_tool_result(result, {"arguments": arguments})
            results.append(legacy)
            already_ran.add(canonical_name)
            existing_results.append(legacy)
        return results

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
            canonical_name = self._canonical_tool_name(tool_request.get("tool_name"))
            if canonical_name == "rag.retrieve" and context.get("rag_retrieval"):
                results.append(self._reused_rag_tool_result(context["rag_retrieval"], tool_request))
                continue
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
        if intent in {
            "career_planning",
            "resume_diagnosis",
            "jd_matching",
            "interview_prep",
            "job_recommendation",
            "job_search",
            "task_followup",
            "offer_analysis",
            "general_qa",
        }:
            calls.append({
                "tool_name": "rag.retrieve",
                "arguments": {
                    "query": request.message or "",
                    "intent": intent,
                    "knowledge_types": RAGService.knowledge_types_for_intent(intent),
                    "limit": 8,
                },
            })
        if intent in {"jd_matching", "resume_diagnosis", "interview_prep", "star_answer"}:
            calls.append({"tool_name": "resume.parse", "arguments": {"resume_file_id": "default"}})
        if intent in {"job_search", "job_recommendation", "career_planning", "jd_matching", "interview_prep"}:
            job_limit = self._job_candidate_pool_limit(request)
            job_search_arguments = {"query": request.message or "目标岗位", "limit": job_limit}
            city = self._city_from_message(request.message or "")
            if city:
                job_search_arguments["city"] = city
            exclude_ids = requested_excluded_job_ids(request)
            if exclude_ids:
                job_search_arguments["exclude_job_ids"] = exclude_ids
            exclude_signatures = requested_excluded_job_signatures(request)
            if exclude_signatures:
                job_search_arguments["exclude_job_signatures"] = exclude_signatures
            calls.append({
                "tool_name": "job.search",
                "arguments": job_search_arguments,
            })
        if intent in {"job_recommendation", "career_planning", "job_search"}:
            calls.append({"tool_name": "company.search", "arguments": {"query": request.message or "目标公司", "limit": 6}})
        if intent in {"jd_matching", "resume_diagnosis", "interview_prep"} and self._should_parse_jd(request, context, evidence):
            calls.append({"tool_name": "jd.parse", "arguments": {}})
        if intent in {"jd_matching", "resume_diagnosis"} and self._should_run_match_score(intent, request, context, evidence):
            calls.append({"tool_name": "job.match_score", "arguments": {}})
        if intent in {"jd_matching", "resume_diagnosis", "career_planning"}:
            calls.append({
                "tool_name": "skill.gap_analyze",
                "arguments": {"target_text": request.message or ""},
            })
        if intent == "resume_diagnosis" and self._wants_resume_rewrite(request):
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
        if intent == "task_followup":
            calls.append({"tool_name": "application.record_list", "arguments": {"limit": 20}})
        return calls

    def _reused_rag_tool_result(self, rag_payload: Dict[str, Any], request: Dict[str, Any]) -> Dict[str, Any]:
        items = rag_payload.get("items") or []
        knowledge_types = rag_payload.get("knowledge_types") or []
        return {
            "tool_name": "rag_retriever",
            "canonical_tool_name": "rag.retrieve",
            "tool_call_id": None,
            "input": request.get("arguments") or {},
            "output": rag_payload,
            "status": "success",
            "error": None,
            "summary": f"复用已完成的 RAG 检索：{len(items)} 条证据，覆盖 {len(knowledge_types)} 类知识。",
            "warnings": rag_payload.get("warnings") or [],
            "result": {
                "tool_name": "rag.retrieve",
                "status": "succeeded",
                "result": rag_payload,
                "summary": "reused_orchestrator_rag",
                "metadata": {"reused": True},
            },
        }

    def _has_jd_context(self, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> bool:
        selected_job = extract_selected_job(context)
        if job_to_jd_text(selected_job):
            return True
        return bool(self._first_evidence_job(evidence).get("content"))

    def _message_has_target_signal(self, request: ChatRequest) -> bool:
        text = f"{request.scene_type or ''} {request.message or ''}".lower()
        direct_markers = ["jd", "岗位", "职位", "目标", "公司", "投递", "值得投"]
        if any(marker in text for marker in direct_markers):
            return True
        role_markers = [
            "ai",
            "agent",
            "llm",
            "工程师",
            "产品",
            "算法",
            "后端",
            "前端",
            "数据",
            "运营",
            "设计",
            "实习",
        ]
        if any(word in text for word in ["适合", "匹配"]) and any(role in text for role in role_markers):
            return True
        return False

    def _should_parse_jd(self, request: ChatRequest, context: Dict[str, Any], evidence: List[Dict[str, Any]]) -> bool:
        if self._has_jd_context(context, evidence):
            return True
        return "jd" in f"{request.scene_type or ''} {request.message or ''}".lower()

    def _should_run_match_score(
        self,
        intent: str,
        request: ChatRequest,
        context: Dict[str, Any],
        evidence: List[Dict[str, Any]],
    ) -> bool:
        if self._has_jd_context(context, evidence):
            return True
        if intent in {"jd_matching", "resume_diagnosis"}:
            return self._message_has_target_signal(request)
        return False

    def _wants_resume_rewrite(self, request: ChatRequest) -> bool:
        message = request.message or ""
        return any(word in message for word in ["改写", "优化", "重写", "生成版本", "直接改"])

    def _canonical_names_from_results(self, results: List[Dict[str, Any]]) -> set:
        names = set()
        for item in results:
            for key in [item.get("canonical_tool_name"), item.get("tool_name")]:
                if key:
                    names.add(self._canonical_tool_name(key))
            payload = item.get("result") or {}
            if payload.get("tool_name"):
                names.add(self._canonical_tool_name(payload["tool_name"]))
        return names

    def _canonical_tool_name(self, tool_name: Optional[str]) -> str:
        if not tool_name:
            return ""
        try:
            return self.registry.canonical_name(tool_name)
        except Exception:
            return tool_name

    def _arguments_for_tool(
        self,
        canonical_name: str,
        request: ChatRequest,
        context: Dict[str, Any],
        evidence: List[Dict[str, Any]],
        existing_results: List[Dict[str, Any]],
    ) -> Optional[Dict[str, Any]]:
        selected_job = extract_selected_job(context)
        evidence_job = self._first_evidence_job(evidence)
        message = request.message or ""
        if canonical_name == "memory.read":
            return {"query": message, "limit": 8}
        if canonical_name == "resume.parse":
            return {"resume_file_id": "default"}
        if canonical_name == "jd.parse":
            return {}
        if canonical_name == "job.search":
            payload = {
                "query": message or "目标岗位",
                "limit": self._job_candidate_pool_limit(request),
            }
            city = self._city_from_message(message)
            if city:
                payload["city"] = city
            exclude_ids = requested_excluded_job_ids(request)
            if exclude_ids:
                payload["exclude_job_ids"] = exclude_ids
            exclude_signatures = requested_excluded_job_signatures(request)
            if exclude_signatures:
                payload["exclude_job_signatures"] = exclude_signatures
            return payload
        if canonical_name == "company.search":
            return {"query": selected_job.get("company") or message or "目标公司", "limit": 8}
        if canonical_name == "company.research":
            return {"query": selected_job.get("company") or (evidence_job or {}).get("company") or message, "limit": 8}
        if canonical_name == "job.match_score":
            return {}
        if canonical_name == "skill.gap_analyze":
            return {"target_text": message}
        if canonical_name == "resume.optimize_suggestions":
            return {"instruction": message, "target_job_title": selected_job.get("title") or selected_job.get("position")}
        if canonical_name == "resume.version_create":
            optimized = self._tool_output(existing_results, "resume_rewriter").get("optimized_resume")
            content = self._resume_version_content(optimized)
            if not content:
                return None
            return {
                "title": f"{selected_job.get('title') or selected_job.get('position') or '目标岗位'}简历版本",
                "content": content,
                "target_job_title": selected_job.get("title") or selected_job.get("position"),
                "source_resume_id": "default",
            }
        if canonical_name == "interview.question_generate":
            return {"target_role": selected_job.get("title") or selected_job.get("position") or message, "question_count": 8}
        if canonical_name == "career.plan":
            return {"candidate_roles": self._candidate_roles_from_evidence(evidence)}
        if canonical_name == "offer.analyze":
            return {"offer_text": message}
        if canonical_name == "rag.retrieve":
            return {
                "query": message,
                "intent": getattr(request, "scene_type", None) or "general_qa",
                "knowledge_types": ["all"],
                "limit": 8,
            }
        if canonical_name == "knowledge.retrieve":
            return {"query": message}
        if canonical_name == "reflection.write":
            return {"topic": "求职进展", "facts": message}
        if canonical_name == "application.record_list":
            return {"limit": 20}
        if canonical_name == "application.record_create":
            job = selected_job or evidence_job or {}
            company = job.get("company")
            position = job.get("title") or job.get("position")
            if not company or not position:
                return None
            return {
                "company_name": company,
                "position": position,
                "status": "applied" if any(word in message for word in ["已投", "投递了", "记录投递", "帮我记录"]) else "wishlist",
                "job_url": job.get("url"),
                "location": str(job.get("city") or job.get("location") or ""),
                "salary": job.get("salary"),
                "notes": "由 Jojo 根据当前对话生成，请确认后保存。",
            }
        if canonical_name == "job.save":
            job_id = selected_job.get("job_id") or selected_job.get("id") or (evidence_job or {}).get("job_id")
            return {"job_id": str(job_id), "reason": "Jojo 短名单候选"} if job_id else None
        if canonical_name == "job.application_link_extract":
            job_id = selected_job.get("job_id") or selected_job.get("id") or (evidence_job or {}).get("job_id")
            if job_id and (context.get("db_available") or not (evidence_job or {}).get("content")):
                return {"job_id": str(job_id)}
            jd_text = (evidence_job or {}).get("content") or message
            return {"job_id": str(job_id), "jd_text": jd_text} if jd_text else None
        if canonical_name in {"reminder.create_internal", "calendar.reminder_create"}:
            return {"title": "跟进投递进展", "notes": message}
        if canonical_name == "email.draft_create":
            subject = f"关于{selected_job.get('title') or selected_job.get('position') or '求职机会'}的跟进"
            body = "您好，\n\n我想礼貌跟进一下此前沟通的求职进展。如有需要补充的信息或材料，我可以及时提供。\n\n谢谢！"
            return {"subject": subject, "body": body, "purpose": "job_followup"}
        return None

    def _first_evidence_job(self, evidence: List[Dict[str, Any]]) -> Dict[str, Any]:
        for item in evidence:
            if item.get("source_type") != "job_description":
                continue
            metadata = item.get("metadata") or {}
            return {
                "job_id": item.get("job_id") or metadata.get("job_id") or item.get("source_id"),
                "title": item.get("title"),
                "company": metadata.get("company"),
                "city": metadata.get("location"),
                "salary": metadata.get("salary"),
                "url": metadata.get("url"),
                "content": item.get("content"),
            }
        return {}

    def _resume_version_content(self, optimized: Any) -> str:
        if isinstance(optimized, dict):
            for key in ["raw_markdown", "markdown", "content", "summary"]:
                if optimized.get(key):
                    return str(optimized[key])
            return truncate(str(optimized), 18000)
        return str(optimized or "")

    def _candidate_roles_from_evidence(self, evidence: List[Dict[str, Any]]) -> List[str]:
        roles = []
        for item in evidence[:4]:
            title = (item.get("title") or "").split(" - ", 1)[-1]
            if title and title not in roles:
                roles.append(title)
        return roles

    def _city_from_message(self, message: str) -> Optional[str]:
        text = str(message or "")
        for city in [
            "北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "苏州",
            "武汉", "西安", "厦门", "长沙", "郑州", "重庆", "天津", "远程"
        ]:
            if city in text:
                return city
        return None

    def _job_candidate_pool_limit(self, request: ChatRequest) -> int:
        requested = requested_recommendation_count(request, default=3, max_count=5)
        return max(8, min(12, requested * 4))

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
        if result.tool_name == "resume.version_create":
            return result.result or {}
        if result.tool_name == "interview.question_generate":
            return result.result or {}
        if result.tool_name == "career.plan":
            return result.result or {}
        if result.tool_name in {"company.search", "company.research"}:
            return result.result or {}
        if result.tool_name in {"application.record_create", "application.record_list", "application.record_update"}:
            return result.result or {}
        if result.tool_name in {"job.save", "job.application_link_extract"}:
            return result.result or {}
        if result.tool_name in {"reminder.create_internal", "calendar.reminder_create"}:
            return result.result or {}
        if result.tool_name in {"email.draft_create", "interview.record_create", "interview.record_update"}:
            return result.result or {}
        if result.tool_name == "offer.analyze":
            return result.result or {}
        if result.tool_name in {"rag.retrieve", "knowledge.retrieve"}:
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
            "resume.version_create": "resume_version_create",
            "company.search": "company_search",
            "company.research": "company_research",
            "interview.question_generate": "interview_question_generator",
            "career.plan": "career_path_planner",
            "task.create": "task_create",
            "task.update": "task_update",
            "application.record_create": "application_tracker",
            "application.record_list": "application_record_list",
            "application.record_update": "application_record_update",
            "job.save": "job_save",
            "job.application_link_extract": "application_link_extract",
            "reminder.create_internal": "internal_reminder_create",
            "memory.candidate_create": "memory_writer",
            "email.draft_create": "email_draft",
            "calendar.reminder_create": "calendar_reminder",
            "interview.record_create": "interview_record_create",
            "interview.record_update": "interview_record_update",
            "offer.analyze": "offer_analyzer",
            "rag.retrieve": "rag_retriever",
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
            "input": {"source": "jobs + saved_jobs", "limit": 3},
            "output": {
                "matched_jobs": [
                    {
                        "source_id": item["source_id"],
                        "title": item["title"],
                        "score": item["relevance_score"],
                        "company": item["metadata"].get("company"),
                    }
                    for item in evidence
                    if item["source_type"] == "job_description" and not is_unknown_company((item.get("metadata") or {}).get("company"))
                ][:3]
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
