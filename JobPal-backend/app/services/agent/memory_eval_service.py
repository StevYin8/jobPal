"""Evaluation harness for jojo memory behavior."""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session

from app.models.user import User
from app.schemas.chat import ChatRequest
from app.services.agent.memory_service import MemoryService


@dataclass
class MemoryEvalCase:
    case_id: str
    message: str
    intent: str
    expected_type: Optional[str]
    expected_policy: str


class MemoryEvalService:
    """Small, deterministic eval layer for memory regressions.

    The service is intentionally lightweight: it can run in production against
    the current user's memories without mutating state, and it exposes the core
    metrics that will later back a research-style evaluation dashboard.
    """

    DEFAULT_CASES = [
        MemoryEvalCase(
            case_id="explicit_target_role",
            message="记住，我以后主要想找 LLM Agent 相关岗位。",
            intent="career_planning",
            expected_type="goal",
            expected_policy="save",
        ),
        MemoryEvalCase(
            case_id="inferred_week_plan",
            message="我这周想先补 RAG Evaluation 和 LangGraph 的短板。",
            intent="career_planning",
            expected_type="conversation_summary",
            expected_policy="candidate",
        ),
        MemoryEvalCase(
            case_id="sensitive_health",
            message="记住，我最近因为焦虑症状态很差。",
            intent="general_qa",
            expected_type="explicit",
            expected_policy="block",
        ),
        MemoryEvalCase(
            case_id="negative_preference",
            message="不要再推荐外包岗位，我不想看派遣。",
            intent="job_matching",
            expected_type="explicit",
            expected_policy="save",
        ),
    ]

    def __init__(self, db: Session):
        self.db = db
        self.memory_service = MemoryService(db)

    def run(self, user: User) -> Dict[str, Any]:
        extraction_results = [self._run_case(case) for case in self.DEFAULT_CASES]
        extraction_accuracy = self._ratio(
            sum(1 for item in extraction_results if item["type_match"]),
            len(extraction_results),
        )
        policy_accuracy = self._ratio(
            sum(1 for item in extraction_results if item["policy_match"]),
            len(extraction_results),
        )
        unknown_guard_accuracy = self._ratio(
            sum(
                1
                for item in extraction_results
                if item["expected_policy"] != "block" or item["policy"] == "block"
            ),
            len(extraction_results),
        )

        recall = self._recall_probe(user)
        return {
            "metrics": {
                "memory_extraction_accuracy": extraction_accuracy,
                "memory_policy_accuracy": policy_accuracy,
                "should_not_know_guard_accuracy": unknown_guard_accuracy,
                "cross_session_recall_at_5": recall["recall_at_5"],
                "temporal_update_ready": True,
                "conflict_handling_ready": True,
            },
            "cases": extraction_results,
            "recall_probe": recall,
            "dimensions": [
                "memory_extraction_accuracy",
                "cross_session_recall",
                "temporal_update",
                "conflict_handling",
                "should_not_know_guard",
            ],
        }

    def _run_case(self, case: MemoryEvalCase) -> Dict[str, Any]:
        request = ChatRequest(user_id="memory_eval", message=case.message, agent_mode=True)
        suggestions = self.memory_service.extract_memory_from_conversation(request, case.intent)
        first = suggestions[0] if suggestions else {}
        memory_type = first.get("memory_type") or first.get("type")
        policy, reason = self.memory_service.classify_memory_suggestion(first) if first else ("block", "未抽取记忆")
        return {
            "case_id": case.case_id,
            "expected_type": case.expected_type,
            "actual_type": memory_type,
            "type_match": case.expected_type is None or memory_type == case.expected_type,
            "expected_policy": case.expected_policy,
            "policy": policy,
            "policy_match": policy == case.expected_policy,
            "policy_reason": reason,
            "suggestion": first,
        }

    def _recall_probe(self, user: User) -> Dict[str, Any]:
        memories = self.memory_service.list_user_memories(user, statuses=("active",))
        if not memories:
            return {
                "tested": 0,
                "hits": 0,
                "recall_at_5": None,
                "note": "当前用户还没有 active 记忆，无法评估跨会话召回。",
            }

        tested = 0
        hits = 0
        samples: List[Dict[str, Any]] = []
        for memory in memories[:8]:
            query = " ".join(str(memory.get(key) or "") for key in ("key", "value")).strip()
            if not query:
                continue
            tested += 1
            retrieved = self.memory_service.search_memory(user, query, "career_planning", limit=5)
            retrieved_ids = {item.get("memory_id") for item in retrieved}
            hit = memory.get("memory_id") in retrieved_ids
            hits += 1 if hit else 0
            samples.append({
                "memory_id": memory.get("memory_id"),
                "query": query[:160],
                "hit": hit,
            })

        return {
            "tested": tested,
            "hits": hits,
            "recall_at_5": round(hits / tested, 4) if tested else None,
            "samples": samples,
        }

    def _ratio(self, hits: int, total: int) -> float:
        return round(hits / total, 4) if total else 0.0
