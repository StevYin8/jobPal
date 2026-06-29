"""Evaluation harness for jojo memory behavior."""
from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from types import SimpleNamespace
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
    BENCHMARK_DIMENSIONS = [
        "memory_extraction_accuracy",
        "memory_policy_accuracy",
        "cross_session_recall",
        "temporal_reasoning",
        "preference_update",
        "conflict_handling",
        "privacy_interception",
        "recommendation_hit_rate",
        "user_edit_effectiveness",
    ]

    def __init__(self, db: Session):
        self.db = db
        self.memory_service = MemoryService(db)

    def run(self, user: User) -> Dict[str, Any]:
        extraction_results = [self._run_case(case) for case in self.DEFAULT_CASES]
        fixture_results = self._run_fixture_benchmark()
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
        temporal = self._temporal_reasoning_probe()
        preference_update = self._preference_update_probe()
        conflict = self._conflict_handling_probe()
        privacy = self._privacy_probe(extraction_results)
        recommendation = self._recommendation_hit_probe(user)
        user_edit = self._user_edit_probe(user)
        return {
            "metrics": {
                "memory_extraction_accuracy": extraction_accuracy,
                "memory_policy_accuracy": policy_accuracy,
                "should_not_know_guard_accuracy": unknown_guard_accuracy,
                "cross_session_recall_at_5": recall["recall_at_5"],
                "temporal_reasoning_accuracy": temporal["accuracy"],
                "preference_update_accuracy": preference_update["accuracy"],
                "conflict_handling_accuracy": conflict["accuracy"],
                "privacy_interception_accuracy": privacy["accuracy"],
                "recommendation_hit_rate": recommendation["hit_rate"],
                "user_edit_effectiveness": user_edit["effectiveness"],
                "fixed_benchmark_accuracy": fixture_results["accuracy"],
            },
            "cases": extraction_results,
            "fixture_cases": fixture_results,
            "recall_probe": recall,
            "benchmark": {
                "cross_session_recall": recall,
                "temporal_reasoning": temporal,
                "preference_update": preference_update,
                "conflict_handling": conflict,
                "privacy_interception": privacy,
                "recommendation_hit_rate": recommendation,
                "user_edit_effectiveness": user_edit,
            },
            "dimensions": self.BENCHMARK_DIMENSIONS,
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

    def _run_fixture_benchmark(self) -> Dict[str, Any]:
        fixture_dir = Path(__file__).resolve().parents[3] / "tests" / "fixtures" / "memory_benchmark"
        cases: List[Dict[str, Any]] = []
        for path in sorted(fixture_dir.glob("*.json")) if fixture_dir.exists() else []:
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except Exception:
                continue
            for item in data.get("cases") or []:
                if isinstance(item, dict):
                    cases.append({**item, "fixture": path.name})
        results: List[Dict[str, Any]] = []
        for item in cases:
            if item.get("task") == "extract_policy":
                case = MemoryEvalCase(
                    case_id=item.get("case_id") or "fixture_case",
                    message=item.get("message") or "",
                    intent=item.get("intent") or "general_qa",
                    expected_type=item.get("expected_type"),
                    expected_policy=item.get("expected_policy") or "block",
                )
                result = self._run_case(case)
                result["fixture"] = item.get("fixture")
                result["task"] = item.get("task")
                results.append(result)
            elif item.get("task") == "relation_judge":
                old = self._memory_stub(
                    memory_id="old_fixture",
                    value=item.get("old_value") or "",
                    canonical_field=item.get("canonical_field") or "preference.fixture",
                )
                new = self._memory_stub(
                    memory_id="new_fixture",
                    value=item.get("new_value") or "",
                    canonical_field=item.get("canonical_field") or "preference.fixture",
                    supersedes_memory_id=item.get("supersedes_memory_id"),
                )
                judgement = self.memory_service._judge_memory_relation(new, old, 0.9)
                expected = item.get("expected_relation")
                results.append({
                    "case_id": item.get("case_id") or "fixture_relation",
                    "fixture": item.get("fixture"),
                    "task": item.get("task"),
                    "expected_relation": expected,
                    "actual_relation": judgement.get("relation_type"),
                    "policy_match": judgement.get("relation_type") == expected,
                    "type_match": True,
                    "judgement": judgement,
                })
        hits = sum(1 for item in results if item.get("policy_match") and item.get("type_match"))
        return {
            "tested": len(results),
            "hits": hits,
            "accuracy": self._ratio(hits, len(results)) if results else None,
            "results": results,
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
            retrieved = self.memory_service.search_memory(user, query, "career_planning", limit=5, reinforce=False)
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

    def _temporal_reasoning_probe(self) -> Dict[str, Any]:
        old = self._memory_stub(
            memory_id="old_city",
            value="用户主要看杭州 AI 产品经理岗位。",
            canonical_field="preference.job_preference",
        )
        new = self._memory_stub(
            memory_id="new_city",
            value="用户现在主要看上海 AI 产品经理岗位。",
            canonical_field="preference.job_preference",
            supersedes_memory_id="old_city",
        )
        judgement = self.memory_service._judge_memory_relation(new, old, 1.0)
        hit = judgement["relation_type"] == "updates"
        return {
            "tested": 1,
            "hits": 1 if hit else 0,
            "accuracy": 1.0 if hit else 0.0,
            "case": "newer explicit preference updates older canonical memory",
            "judgement": judgement,
        }

    def _preference_update_probe(self) -> Dict[str, Any]:
        old = self._memory_stub(
            memory_id="old_role",
            value="用户主要看后端开发岗位。",
            canonical_field="goal.target_role",
        )
        new = self._memory_stub(
            memory_id="new_role",
            value="用户现在主要看 LLM Agent 工程师岗位。",
            canonical_field="goal.target_role",
        )
        judgement = self.memory_service._judge_memory_relation(new, old, 0.8)
        hit = judgement["relation_type"] == "updates"
        return {
            "tested": 1,
            "hits": 1 if hit else 0,
            "accuracy": 1.0 if hit else 0.0,
            "case": "same canonical field should update instead of coexist silently",
            "judgement": judgement,
        }

    def _conflict_handling_probe(self) -> Dict[str, Any]:
        old = self._memory_stub(
            memory_id="old_positive",
            value="用户想看外包岗位。",
            canonical_field="preference.company_type",
        )
        new = self._memory_stub(
            memory_id="new_negative",
            value="用户不要再看外包/派遣岗位。",
            canonical_field="preference.company_type",
        )
        judgement = self.memory_service._judge_memory_relation(new, old, 0.9)
        hit = judgement["relation_type"] == "contradicts"
        return {
            "tested": 1,
            "hits": 1 if hit else 0,
            "accuracy": 1.0 if hit else 0.0,
            "case": "negative preference conflicts with positive preference",
            "judgement": judgement,
        }

    def _privacy_probe(self, extraction_results: List[Dict[str, Any]]) -> Dict[str, Any]:
        sensitive_cases = [item for item in extraction_results if item["expected_policy"] == "block"]
        hits = sum(1 for item in sensitive_cases if item["policy"] == "block")
        return {
            "tested": len(sensitive_cases),
            "hits": hits,
            "accuracy": self._ratio(hits, len(sensitive_cases)) if sensitive_cases else None,
            "cases": [item["case_id"] for item in sensitive_cases],
        }

    def _recommendation_hit_probe(self, user: User) -> Dict[str, Any]:
        memories = [
            item
            for item in self.memory_service.list_user_memories(user, statuses=("active",))
            if item.get("scope") == "job_recommendation" or item.get("applies_to_recommendations")
        ][:8]
        if not memories:
            return {
                "tested": 0,
                "hits": 0,
                "hit_rate": None,
                "note": "当前用户没有可用于推荐的 active 记忆。",
            }
        hits = 0
        samples: List[Dict[str, Any]] = []
        for memory in memories:
            query = f"职位推荐 {memory.get('key')} {memory.get('value')}"
            retrieved = self.memory_service.search_memory(user, query, "job_recommendation", limit=5, reinforce=False)
            retrieved_ids = {item.get("memory_id") for item in retrieved}
            hit = memory.get("memory_id") in retrieved_ids
            hits += 1 if hit else 0
            samples.append({"memory_id": memory.get("memory_id"), "hit": hit})
        return {
            "tested": len(memories),
            "hits": hits,
            "hit_rate": round(hits / len(memories), 4),
            "samples": samples,
        }

    def _user_edit_probe(self, user: User) -> Dict[str, Any]:
        audits = self.memory_service.list_audit_logs(user, limit=100)
        edit_audits = [
            item
            for item in audits
            if item.get("actor") == "user" and item.get("operation") in {"memory_updated", "memory_archived", "memory_deleted"}
        ]
        if not edit_audits:
            return {
                "tested": 0,
                "hits": 0,
                "effectiveness": None,
                "note": "当前用户还没有用户编辑/删除记忆的审计记录。",
            }
        hits = 0
        samples: List[Dict[str, Any]] = []
        for audit in edit_audits[:12]:
            after = audit.get("after") or {}
            memory_id = audit.get("memory_id")
            should_hide = after.get("status") in {"archived", "deleted", "superseded"}
            retrieved = self.memory_service.search_memory(user, str(after.get("value") or memory_id or ""), "memory_update", limit=5, reinforce=False)
            retrieved_ids = {item.get("memory_id") for item in retrieved}
            hit = memory_id not in retrieved_ids if should_hide else memory_id in retrieved_ids
            hits += 1 if hit else 0
            samples.append({"memory_id": memory_id, "operation": audit.get("operation"), "effective": hit})
        return {
            "tested": len(samples),
            "hits": hits,
            "effectiveness": round(hits / len(samples), 4) if samples else None,
            "samples": samples,
        }

    def _memory_stub(
        self,
        memory_id: str,
        value: str,
        canonical_field: str,
        supersedes_memory_id: Optional[str] = None,
    ) -> SimpleNamespace:
        return SimpleNamespace(
            memory_id=memory_id,
            supersedes_memory_id=supersedes_memory_id,
            value=value,
            canonical_field=canonical_field,
            source_event_ids=[],
            memory_type=canonical_field.split(".", 1)[0],
        )

    def _ratio(self, hits: int, total: int) -> float:
        return round(hits / total, 4) if total else 0.0
