"""Agent orchestration entrypoint for jojo."""
from typing import Any, Dict

from sqlalchemy.orm import Session

from app.models.user import User
from app.schemas.chat import ChatRequest
from app.services.agent.career_planning_engine import CareerPlanningEngine
from app.services.agent.context_loader import AgentContextLoader
from app.services.agent.intent_router import IntentRouter
from app.services.agent.llm_job_recommendation_service import LLMJobRecommendationService
from app.services.agent.memory_service import MemoryService
from app.services.agent.planner import AgentPlanner
from app.services.agent.rag_service import RAGService
from app.services.agent.user_model_service import CareerUserModelService
from app.services.agent.response_composer import ResponseComposer, render_agent_prompt_context
from app.services.agent.tool_service import ToolService
from app.services.agent.utils import requested_recommendation_count


class AgentOrchestrator:
    def __init__(self, db: Session):
        self.db = db
        self.context_loader = AgentContextLoader(db)
        self.memory_service = MemoryService(db)
        self.rag_service = RAGService(db)
        self.tool_service = ToolService()
        self.job_recommendation_service = LLMJobRecommendationService(ai_service=self.tool_service.ai_service)
        self.user_model_service = CareerUserModelService(db)
        self.career_planning_engine = CareerPlanningEngine(db)

    @staticmethod
    def _profile_context(context: Dict[str, Any]) -> Dict[str, Any]:
        summary_profile = (context.get("context_summary") or {}).get("profile") or {}
        account_profile = context.get("account_profile") or {}
        if not isinstance(summary_profile, dict):
            summary_profile = {}
        if not isinstance(account_profile, dict):
            account_profile = {}
        merged = {**summary_profile, **account_profile}
        for key in ("skills", "experiences", "projects", "educations", "languages"):
            if not merged.get(key) and summary_profile.get(key):
                merged[key] = summary_profile[key]
        return merged

    def run(self, user: User, request: ChatRequest) -> Dict[str, Any]:
        route = IntentRouter.route(request)
        if route["intent"] == "small_talk":
            return {
                "intent": route,
                "plan": [],
                "evidence": [],
                "tool_results": [],
                "memory_summary": "",
                "retrieved_memories": [],
                "memory_plan": None,
                "working_context": None,
                "memory_prompt_sections": {},
                "memory_command": None,
                "rag_retrieval": {"items": []},
                "profile_context": {},
                "resume_context": [],
                "user_model": {},
                "career_plan": None,
                "job_recommendation_result": None,
                "memory_suggestions": [],
                "written_memories": [],
                "memory_candidates": [],
                "blocked_memories": [],
                "structured_response": None,
            }
        requested_job_count = requested_recommendation_count(request, default=3, max_count=5)
        context = self.context_loader.load(user, request)
        user_model = self.user_model_service.build(user)
        context["career_user_model"] = user_model
        chat_event_id = None
        try:
            event_result = self.memory_service.record_event(
                user,
                {
                    "event_type": "chat_user_message",
                    "session_id": request.user_id,
                    "subject_type": "chat",
                    "source": "jojo_chat",
                    "text": request.message,
                    "payload": {
                        "scene_type": request.scene_type,
                        "agent_mode": request.agent_mode,
                    },
                    "importance": 0.35,
                },
                promote=False,
            )
            chat_event_id = (event_result.get("event") or {}).get("event_id")
        except Exception:
            chat_event_id = None
        memory_command = None
        if route["intent"] == "memory_update":
            memory_command = self.memory_service.handle_memory_command(user, request.message)
        memory_plan = self.memory_service.plan_memory_context(user, request.message, route["intent"], reinforce=False)
        memories = memory_plan["retrieved_memories"]
        memory_summary = memory_plan["prompt_sections"]["confirmed_memories"]

        rag_payload = self.rag_service.retrieve(
            query_text=request.message,
            intent=route["intent"],
            context=context,
            user=user,
            limit=8,
        )
        context["rag_retrieval"] = rag_payload
        evidence = rag_payload.get("items") or []

        tool_results = self.tool_service.run_tools(route["intent"], request, context, evidence, user=user, db=self.db)
        career_plan = None
        if CareerPlanningEngine.should_plan(route["intent"], request):
            career_plan = self.career_planning_engine.build(
                user=user,
                request=request,
                route=route,
                context=context,
                user_model=user_model,
                memories=memories,
                evidence=evidence,
                tool_results=tool_results,
            )
            plan_tool_results = self.tool_service.run_plan_tools(
                (career_plan or {}).get("execution_plan") or {},
                request,
                context,
                evidence,
                existing_results=list(tool_results),
                user=user,
                db=self.db,
            )
            if plan_tool_results:
                tool_results.extend(plan_tool_results)
                career_plan = self.career_planning_engine.build(
                    user=user,
                    request=request,
                    route=route,
                    context=context,
                    user_model=user_model,
                    memories=memories,
                    evidence=evidence,
                    tool_results=tool_results,
                )
        memory_suggestions = []
        if not memory_command or memory_command.get("action") in {"unknown", "explain"}:
            memory_suggestions = self.memory_service.extract_memory_from_conversation(request, route["intent"])
        if chat_event_id:
            for suggestion in memory_suggestions:
                refs = suggestion.get("source_refs") or []
                refs.append({"type": "event", "event_id": chat_event_id, "event_type": "chat_user_message"})
                suggestion["source_refs"] = refs
                suggestion["source_event_ids"] = list({*(suggestion.get("source_event_ids") or []), chat_event_id})
        written_memories, memory_candidates, blocked_memories = self.memory_service.persist_memory_decisions(user, memory_suggestions)

        plan = AgentPlanner.plan(route["intent"], route["requires_tools"])
        profile_context = self._profile_context(context)
        resume_context = context.get("resumes") or []
        job_recommendation_result = self.job_recommendation_service.recommend(
            intent=route["intent"],
            request=request,
            tool_results=tool_results,
            profile_context=profile_context,
            resume_context=resume_context,
            user_model=user_model,
            memory_plan=memory_plan,
            requested_count=requested_job_count,
        )
        trace = {
            "intent": route,
            "plan": plan,
            "evidence": evidence[:8],
            "tool_results": tool_results,
            "memory_summary": memory_summary,
            "retrieved_memories": memories,
            "memory_plan": memory_plan,
            "working_context": memory_plan.get("working_context"),
            "memory_prompt_sections": memory_plan.get("prompt_sections"),
            "memory_command": memory_command,
            "rag_retrieval": rag_payload,
            "profile_context": profile_context,
            "resume_context": resume_context,
            "user_model": user_model,
            "career_plan": career_plan,
            "job_recommendation_result": job_recommendation_result,
            "memory_suggestions": memory_suggestions,
            "written_memories": written_memories,
            "memory_candidates": memory_candidates,
            "blocked_memories": blocked_memories,
            "recommendation_constraints": {
                "requested_job_count": requested_job_count,
                "source": "user_message_or_agent_options",
            },
        }
        trace["structured_response"] = ResponseComposer.compose(
            route["intent"],
            evidence[:8],
            tool_results,
            memory_suggestions,
            written_memories,
            career_plan=career_plan,
            requested_job_count=requested_job_count,
            job_recommendation_result=job_recommendation_result,
        )
        return trace


__all__ = ["AgentOrchestrator", "IntentRouter", "render_agent_prompt_context"]
