"""Compatibility exports for the jojo agent package.

New code should import from app.services.agent.* directly. This module remains
so older imports resolve to the single agent implementation instead of carrying
a second copy of the orchestration/tool logic.
"""
from app.services.agent.context_loader import AgentContextLoader
from app.services.agent.intent_router import AGENT_INTENTS, IntentRouter
from app.services.agent.memory_service import MemoryService
from app.services.agent.orchestrator import AgentOrchestrator
from app.services.agent.planner import AgentPlanner
from app.services.agent.rag_service import EmbeddingService, RAGService
from app.services.agent.response_composer import ResponseComposer, render_agent_prompt_context
from app.services.agent.tool_service import ToolService
from app.services.agent.utils import (
    cosine as _cosine,
    extract_keywords as _extract_keywords,
    extract_primary_resume_text as _extract_primary_resume_text,
    extract_resume_text_from_blob as _extract_resume_text_from_blob,
    extract_selected_job as _extract_selected_job,
    hash_embedding as _hash_embedding,
    job_to_jd_text as _job_to_jd_text,
    listify as _listify,
    safe_json_loads as _safe_json_loads,
    truncate as _truncate,
)

__all__ = [
    "AGENT_INTENTS",
    "AgentContextLoader",
    "AgentOrchestrator",
    "AgentPlanner",
    "EmbeddingService",
    "IntentRouter",
    "MemoryService",
    "RAGService",
    "ResponseComposer",
    "ToolService",
    "render_agent_prompt_context",
]

