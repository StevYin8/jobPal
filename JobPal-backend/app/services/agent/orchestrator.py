"""Agent orchestration entrypoint for jojo."""
from typing import Any, Dict

from sqlalchemy.orm import Session

from app.models.user import User
from app.schemas.chat import ChatRequest
from app.services.agent.context_loader import AgentContextLoader
from app.services.agent.intent_router import IntentRouter
from app.services.agent.memory_service import MemoryService
from app.services.agent.planner import AgentPlanner
from app.services.agent.rag_service import RAGService
from app.services.agent.user_model_service import CareerUserModelService
from app.services.agent.response_composer import ResponseComposer, render_agent_prompt_context
from app.services.agent.tool_service import ToolService


class AgentOrchestrator:
    def __init__(self, db: Session):
        self.db = db
        self.context_loader = AgentContextLoader(db)
        self.memory_service = MemoryService(db)
        self.rag_service = RAGService(db)
        self.tool_service = ToolService()
        self.user_model_service = CareerUserModelService(db)

    def run(self, user: User, request: ChatRequest) -> Dict[str, Any]:
        route = IntentRouter.route(request)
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

        evidence = []
        if route["requires_retrieval"]:
            evidence.extend(self.rag_service.retrieve_jobs(request.message, context))
        evidence.extend(self.rag_service.retrieve_knowledge(route["intent"]))

        tool_results = self.tool_service.run_tools(route["intent"], request, context, evidence)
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
            "resume_context": context.get("resumes") or [],
            "user_model": user_model,
            "memory_suggestions": memory_suggestions,
            "written_memories": written_memories,
            "memory_candidates": memory_candidates,
            "blocked_memories": blocked_memories,
        }
        trace["structured_response"] = ResponseComposer.compose(
            route["intent"],
            evidence[:8],
            tool_results,
            memory_suggestions,
            written_memories,
        )
        return trace


__all__ = ["AgentOrchestrator", "IntentRouter", "render_agent_prompt_context"]
