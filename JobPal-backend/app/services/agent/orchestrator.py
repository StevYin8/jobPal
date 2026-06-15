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
        memories = self.memory_service.search_memory(user, request.message, route["intent"])
        memory_summary = self.memory_service.generate_memory_summary(memories)

        evidence = []
        if route["requires_retrieval"]:
            evidence.extend(self.rag_service.retrieve_jobs(request.message, context))
        evidence.extend(self.rag_service.retrieve_knowledge(route["intent"]))

        tool_results = self.tool_service.run_tools(route["intent"], request, context, evidence)
        memory_suggestions = self.memory_service.extract_memory_from_conversation(request, route["intent"])
        written_memories = self.memory_service.persist_autosaved_memories(user, memory_suggestions)

        plan = AgentPlanner.plan(route["intent"], route["requires_tools"])
        trace = {
            "intent": route,
            "plan": plan,
            "evidence": evidence[:8],
            "tool_results": tool_results,
            "memory_summary": memory_summary,
            "user_model": user_model,
            "memory_suggestions": memory_suggestions,
            "written_memories": written_memories,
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
