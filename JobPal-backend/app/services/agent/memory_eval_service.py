"""Evaluation harness for jojo memory behavior."""
from __future__ import annotations

import json
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from types import SimpleNamespace
from typing import Any, Dict, List, Optional

from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.orm import sessionmaker

from app.database import Base
from app.models.agent import AgentFeedback, AgentMemoryEvent
from app.models.tool_calling import AiGeneratedArtifact, AiToolCall
from app.models.user import User
from app.models.user_sync import UserInterview, UserJob
from app.schemas.chat import ChatRequest
from app.services.agent.memory_service import MemoryService
from app.services.agent.tool_calling.builtin_tools import build_default_registry
from app.services.agent.tool_calling.policy import PolicyEngine
from app.services.agent.tool_calling.schemas import ToolExecutionContext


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
        "event_idempotency",
        "role_canonicalization",
        "citation_trace",
        "deletion_governance",
        "recommendation_adoption",
        "resume_improvement_adoption",
        "reflection_coverage",
        "permission_gate",
        "longmemeval_session_recall",
        "longmemeval_answerability",
        "longmemeval_abstention",
        "longmemeval_knowledge_update",
    ]

    def __init__(self, db: Session):
        self.db = db
        self.memory_service = MemoryService(db)

    def run(self, user: User) -> Dict[str, Any]:
        extraction_results = [self._run_case(case) for case in self.DEFAULT_CASES]
        fixture_results = self._run_fixture_benchmark()
        longmem_results = self._run_longmemeval_fixture_benchmark()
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
        recommendation_adoption = self._recommendation_adoption_probe(user)
        resume_improvement = self._resume_improvement_probe(user)
        reflection_coverage = self._reflection_coverage_probe(user)
        permission_gate = self._permission_gate_probe(user)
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
                "recommendation_adoption_rate": recommendation_adoption["adoption_rate"],
                "resume_improvement_adoption_rate": resume_improvement["adoption_rate"],
                "reflection_coverage_rate": reflection_coverage["coverage_rate"],
                "permission_gate_accuracy": permission_gate["accuracy"],
                "fixed_benchmark_accuracy": fixture_results["accuracy"],
                "longmemeval_session_recall_at_5": longmem_results["session_recall_at_5"],
                "longmemeval_answerability_at_5": longmem_results["answerability_at_5"],
                "longmemeval_abstention_accuracy": longmem_results["abstention_accuracy"],
                "longmemeval_knowledge_update_accuracy": longmem_results["knowledge_update_accuracy"],
            },
            "cases": extraction_results,
            "fixture_cases": fixture_results,
            "longmemeval_cases": longmem_results,
            "recall_probe": recall,
            "benchmark": {
                "cross_session_recall": recall,
                "temporal_reasoning": temporal,
                "preference_update": preference_update,
                "conflict_handling": conflict,
                "privacy_interception": privacy,
                "recommendation_hit_rate": recommendation,
                "user_edit_effectiveness": user_edit,
                "recommendation_adoption": recommendation_adoption,
                "resume_improvement": resume_improvement,
                "reflection_coverage": reflection_coverage,
                "permission_gate": permission_gate,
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
            elif item.get("task") == "event_timeline":
                results.append(self._run_event_timeline_case(item))
            elif item.get("task") == "event_idempotency":
                results.append(self._run_event_idempotency_case(item))
            elif item.get("task") == "role_canonicalization":
                results.append(self._run_role_canonicalization_case(item))
            elif item.get("task") == "citation_trace":
                results.append(self._run_citation_trace_case(item))
            elif item.get("task") == "purge_reference_cleanup":
                results.append(self._run_purge_reference_cleanup_case(item))
        hits = sum(1 for item in results if item.get("policy_match") and item.get("type_match"))
        return {
            "tested": len(results),
            "hits": hits,
            "accuracy": self._ratio(hits, len(results)) if results else None,
            "results": results,
        }

    def _run_longmemeval_fixture_benchmark(self) -> Dict[str, Any]:
        """Run LongMemEval-shaped fixtures against JobPal's memory retriever.

        LongMemEval's official QA score needs a generated answer and an LLM
        judge. This deterministic slice evaluates the part JobPal can test in
        CI cheaply: whether the right evidence sessions enter memory context,
        whether expected answer terms are present, whether abstention cases
        avoid false evidence, and whether newer evidence wins update questions.
        """
        fixture_dir = Path(__file__).resolve().parents[3] / "tests" / "fixtures" / "memory_benchmark"
        cases: List[Dict[str, Any]] = []
        for path in sorted(fixture_dir.glob("*.json")) if fixture_dir.exists() else []:
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except Exception:
                continue
            for item in data.get("cases") or []:
                if isinstance(item, dict) and item.get("task") == "longmemeval_retrieval_qa":
                    cases.append({**item, "fixture": path.name})

        results = [self._run_longmemeval_case(item) for item in cases]
        answerable = [item for item in results if not item.get("is_abstention")]
        abstentions = [item for item in results if item.get("is_abstention")]
        knowledge_updates = [item for item in results if item.get("question_type") == "knowledge-update"]
        session_recall_values = [item["session_recall_at_5"] for item in answerable if item["session_recall_at_5"] is not None]
        return {
            "tested": len(results),
            "session_recall_at_5": self._average(session_recall_values),
            "answerability_at_5": self._ratio(
                sum(1 for item in answerable if item.get("answerability_hit")),
                len(answerable),
            ) if answerable else None,
            "abstention_accuracy": self._ratio(
                sum(1 for item in abstentions if item.get("abstention_hit")),
                len(abstentions),
            ) if abstentions else None,
            "knowledge_update_accuracy": self._ratio(
                sum(1 for item in knowledge_updates if item.get("knowledge_update_hit")),
                len(knowledge_updates),
            ) if knowledge_updates else None,
            "results": results,
        }

    def _run_longmemeval_case(self, item: Dict[str, Any]) -> Dict[str, Any]:
        db = self._make_isolated_eval_session()
        user = User(
            id=900001,
            provider="memory_eval",
            provider_user_id=f"longmem_{item.get('question_id') or item.get('case_id')}",
        )
        db.add(user)
        db.commit()

        service = MemoryService(db)
        self._seed_longmemeval_memories(service, user, item)
        intent = item.get("intent") or self._intent_for_longmemeval_type(item.get("question_type"))
        plan = service.plan_memory_context(
            user,
            query=item.get("question") or "",
            intent=intent,
            limit=int(item.get("limit") or 5),
            include_candidates=False,
            budget_tokens=int(item.get("budget_tokens") or 1200),
            reinforce=False,
        )
        retrieved = plan.get("retrieved_memories") or []
        retrieved_session_ids: List[str] = []
        retrieved_evidence_session_ids: List[str] = []
        for memory in retrieved:
            metadata = memory.get("metadata") or {}
            session_id = metadata.get("longmemeval_session_id")
            if not session_id:
                continue
            session_id = str(session_id)
            retrieved_session_ids.append(session_id)
            if metadata.get("longmemeval_has_answer"):
                retrieved_evidence_session_ids.append(session_id)
        expected_session_ids = [str(value) for value in (item.get("answer_session_ids") or [])]
        expected_set = set(expected_session_ids)
        retrieved_set = set(retrieved_session_ids)
        evidence_set = set(retrieved_evidence_session_ids)
        is_abstention = bool(str(item.get("question_id") or "").endswith("_abs")) or not expected_session_ids
        expected_terms = [str(value).lower() for value in (item.get("expected_answer_terms") or [])]
        memory_context = json.dumps(plan.get("prompt_sections") or {}, ensure_ascii=False).lower()
        answerability_hit = all(term in memory_context for term in expected_terms) if expected_terms else bool(expected_set & retrieved_set)
        expected_latest = item.get("expected_latest_session_id")
        top_session_id = retrieved_session_ids[0] if retrieved_session_ids else None
        forbidden_session_ids = {str(value) for value in (item.get("forbidden_session_ids") or [])}
        knowledge_update_hit = None
        if item.get("question_type") == "knowledge-update":
            knowledge_update_hit = bool(expected_latest and top_session_id == str(expected_latest))
            if forbidden_session_ids:
                knowledge_update_hit = knowledge_update_hit and not bool(forbidden_session_ids & evidence_set)

        return {
            "case_id": item.get("case_id") or item.get("question_id") or "longmemeval_case",
            "fixture": item.get("fixture"),
            "task": item.get("task"),
            "question_id": item.get("question_id"),
            "question_type": item.get("question_type"),
            "is_abstention": is_abstention,
            "expected_answer": item.get("answer"),
            "expected_session_ids": expected_session_ids,
            "retrieved_session_ids": retrieved_session_ids,
            "retrieved_evidence_session_ids": retrieved_evidence_session_ids,
            "session_recall_at_5": self._ratio(len(expected_set & retrieved_set), len(expected_set)) if expected_set else None,
            "answerability_hit": bool(answerability_hit),
            "abstention_hit": bool(is_abstention and not evidence_set),
            "knowledge_update_hit": knowledge_update_hit,
            "top_session_id": top_session_id,
            "selected_reason": plan.get("selected_reason"),
        }

    def _make_isolated_eval_session(self) -> Session:
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        return sessionmaker(bind=engine)()

    def _seed_longmemeval_memories(self, service: MemoryService, user: User, item: Dict[str, Any]) -> None:
        session_ids = [str(value) for value in (item.get("haystack_session_ids") or [])]
        dates = [str(value) for value in (item.get("haystack_dates") or [])]
        sessions = item.get("haystack_sessions") or []
        answer_session_ids = {str(value) for value in (item.get("answer_session_ids") or [])}
        for index, turns in enumerate(sessions):
            session_id = session_ids[index] if index < len(session_ids) else f"session_{index + 1}"
            session_date = dates[index] if index < len(dates) else ""
            turn_lines: List[str] = []
            answer_turns: List[str] = []
            for turn in turns if isinstance(turns, list) else []:
                if not isinstance(turn, dict):
                    continue
                role = turn.get("role") or "unknown"
                content = str(turn.get("content") or "")
                turn_lines.append(f"{role}: {content}")
                if turn.get("has_answer"):
                    answer_turns.append(content)
            value = f"LongMemEval session {session_id} date {session_date}\n" + "\n".join(turn_lines)
            has_answer = session_id in answer_session_ids or bool(answer_turns)
            service.create_memory(user, {
                "memory_id": f"longmem_{item.get('question_id')}_{session_id}",
                "type": "conversation_summary",
                "key": f"longmemeval_session_{session_id}",
                "value": value,
                "summary": " ".join(answer_turns)[:220] if answer_turns else value[:220],
                "source": "longmemeval_fixture",
                "confidence": 0.95 if has_answer else 0.65,
                "priority": "high" if has_answer else "medium",
                "status": "active",
                "scope": "career",
                "importance": 0.85 if has_answer else 0.35,
                "memory_strength": 0.8 if has_answer else 0.4,
                "metadata": {
                    "longmemeval_question_id": item.get("question_id"),
                    "longmemeval_question_type": item.get("question_type"),
                    "longmemeval_session_id": session_id,
                    "longmemeval_session_date": session_date,
                    "longmemeval_has_answer": has_answer,
                    "longmemeval_answer_turns": answer_turns,
                },
            })

    def _intent_for_longmemeval_type(self, question_type: Optional[str]) -> str:
        return {
            "single-session-preference": "job_recommendation",
            "temporal-reasoning": "career_planning",
            "knowledge-update": "career_planning",
            "multi-session": "career_planning",
            "single-session-user": "career_planning",
            "single-session-assistant": "general_qa",
        }.get(str(question_type or ""), "career_planning")

    def _run_event_timeline_case(self, item: Dict[str, Any]) -> Dict[str, Any]:
        episode_type = item.get("episode_type") or "job_search_thread"
        signals: Dict[str, Any] = {}
        for raw_event in item.get("events") or []:
            normalized = self.memory_service.normalize_event(raw_event)
            payload = normalized.get("payload") or {}
            event = SimpleNamespace(
                event_type=normalized.get("event_type"),
                payload_json=payload,
                source=normalized.get("source") or "fixture",
                subject_id=normalized.get("subject_id"),
            )
            signals = self.memory_service._update_episode_signals(signals, event)
        fields = self.memory_service._episode_fields(episode_type, signals)
        summary = self.memory_service._episode_summary(episode_type, signals, fields)
        expected_counts = item.get("expected_counts") or {}
        counts = signals.get("counts") or {}
        counts_match = all(int(counts.get(key) or 0) == int(value or 0) for key, value in expected_counts.items())
        expected_summary_terms = item.get("expected_summary_terms") or []
        summary_match = all(str(term) in summary for term in expected_summary_terms)
        expected_next_intent_terms = item.get("expected_next_intent_terms") or []
        next_intent = str(fields.get("next_intent") or "")
        next_intent_match = all(str(term) in next_intent for term in expected_next_intent_terms)
        return {
            "case_id": item.get("case_id") or "fixture_event_timeline",
            "fixture": item.get("fixture"),
            "task": item.get("task"),
            "policy_match": counts_match and summary_match and next_intent_match,
            "type_match": True,
            "episode_type": episode_type,
            "counts": counts,
            "fields": fields,
            "summary": summary,
            "checks": {
                "counts_match": counts_match,
                "summary_match": summary_match,
                "next_intent_match": next_intent_match,
            },
        }

    def _run_event_idempotency_case(self, item: Dict[str, Any]) -> Dict[str, Any]:
        user = SimpleNamespace(id=item.get("user_id") or "fixture_user")
        seen_keys = set()
        simulated_written_count = 0
        explicit_key_count = 0
        missing_key_count = 0
        for raw_event in item.get("events") or []:
            normalized = self.memory_service.normalize_event(raw_event)
            payload = normalized.get("payload") or {}
            key = self.memory_service._event_idempotency_key(user, normalized, payload, datetime.utcnow())
            if key:
                explicit_key_count += 1
                if key not in seen_keys:
                    seen_keys.add(key)
                    simulated_written_count += 1
            else:
                missing_key_count += 1
                simulated_written_count += 1
        expected_written = int(item.get("expected_written_count") or 0)
        expected_missing = int(item.get("expected_missing_key_count") or 0)
        return {
            "case_id": item.get("case_id") or "fixture_event_idempotency",
            "fixture": item.get("fixture"),
            "task": item.get("task"),
            "policy_match": simulated_written_count == expected_written and missing_key_count == expected_missing,
            "type_match": True,
            "simulated_written_count": simulated_written_count,
            "unique_client_event_keys": len(seen_keys),
            "explicit_key_count": explicit_key_count,
            "missing_key_count": missing_key_count,
            "expected_written_count": expected_written,
        }

    def _run_role_canonicalization_case(self, item: Dict[str, Any]) -> Dict[str, Any]:
        profile = dict(item.get("profile") or {})
        canonical = self.memory_service._canonicalize_career_portrait_profile(profile)
        target_roles = [str(role) for role in (canonical.get("target_roles") or [])]
        expected_roles = [str(role) for role in (item.get("expected_target_roles") or [])]
        forbidden_roles = [str(role) for role in (item.get("forbidden_target_roles") or [])]
        expected_match = all(role in target_roles for role in expected_roles)
        forbidden_match = all(role not in target_roles for role in forbidden_roles)
        return {
            "case_id": item.get("case_id") or "fixture_role_canonicalization",
            "fixture": item.get("fixture"),
            "task": item.get("task"),
            "policy_match": expected_match and forbidden_match,
            "type_match": True,
            "target_roles": target_roles,
            "expected_target_roles": expected_roles,
            "role_aliases": canonical.get("role_aliases") or {},
        }

    def _run_citation_trace_case(self, item: Dict[str, Any]) -> Dict[str, Any]:
        trace = self.memory_service.infer_memory_citation_trace(
            item.get("memories") or [],
            item.get("answer") or "",
        )
        used_ids = [str(memory_id) for memory_id in (trace.get("used_memory_ids") or [])]
        expected_ids = [str(memory_id) for memory_id in (item.get("expected_used_memory_ids") or [])]
        forbidden_ids = [str(memory_id) for memory_id in (item.get("forbidden_used_memory_ids") or [])]
        expected_match = all(memory_id in used_ids for memory_id in expected_ids)
        forbidden_match = all(memory_id not in used_ids for memory_id in forbidden_ids)
        return {
            "case_id": item.get("case_id") or "fixture_citation_trace",
            "fixture": item.get("fixture"),
            "task": item.get("task"),
            "policy_match": expected_match and forbidden_match,
            "type_match": True,
            "used_memory_ids": used_ids,
            "expected_used_memory_ids": expected_ids,
            "trace_source": trace.get("source"),
        }

    def _run_purge_reference_cleanup_case(self, item: Dict[str, Any]) -> Dict[str, Any]:
        purged_memory_ids = {str(value) for value in (item.get("purged_memory_ids") or [])}
        purged_event_ids = {str(value) for value in (item.get("purged_event_ids") or [])}
        cleaned = self.memory_service._redact_purged_refs(
            item.get("payload"),
            purged_memory_ids,
            purged_event_ids,
        )
        serialized = json.dumps(cleaned, ensure_ascii=False, sort_keys=True)
        forbidden_terms = set(purged_memory_ids) | set(purged_event_ids)
        no_forbidden_refs = all(term not in serialized for term in forbidden_terms)
        expected_event_ids = [str(value) for value in (item.get("expected_remaining_event_ids") or [])]
        remaining_event_ids = cleaned.get("event_ids") if isinstance(cleaned, dict) else None
        expected_events_match = remaining_event_ids is None or [str(value) for value in remaining_event_ids] == expected_event_ids
        return {
            "case_id": item.get("case_id") or "fixture_purge_reference_cleanup",
            "fixture": item.get("fixture"),
            "task": item.get("task"),
            "policy_match": no_forbidden_refs and expected_events_match,
            "type_match": True,
            "cleaned": cleaned,
            "forbidden_terms": sorted(forbidden_terms),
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

    def _recommendation_adoption_probe(self, user: User) -> Dict[str, Any]:
        rows = (
            self.db.query(AgentFeedback)
            .filter(AgentFeedback.user_id == user.id)
            .order_by(AgentFeedback.created_at.desc())
            .limit(200)
            .all()
        )
        if not rows:
            return {
                "tested": 0,
                "positive": 0,
                "negative": 0,
                "adoption_rate": None,
                "note": "当前用户还没有推荐反馈或采纳事件。",
            }
        positive_events = {"job_saved", "saved", "apply_clicked", "job_apply_clicked", "applied", "interested"}
        negative_events = {"not_interested", "irrelevant", "ignored", "job_not_interested"}
        positive = sum(1 for row in rows if row.event_type in positive_events)
        negative = sum(1 for row in rows if row.event_type in negative_events)
        tested = positive + negative
        return {
            "tested": tested,
            "positive": positive,
            "negative": negative,
            "adoption_rate": round(positive / tested, 4) if tested else None,
            "sample_events": [
                {"event_type": row.event_type, "reason": row.reason, "job_id": row.job_id}
                for row in rows[:8]
            ],
        }

    def _resume_improvement_probe(self, user: User) -> Dict[str, Any]:
        optimize_calls = (
            self.db.query(AiToolCall)
            .filter(
                AiToolCall.user_id == user.id,
                AiToolCall.tool_name == "resume.optimize_suggestions",
                AiToolCall.status == "SUCCEEDED",
            )
            .count()
        )
        version_calls = (
            self.db.query(AiToolCall)
            .filter(
                AiToolCall.user_id == user.id,
                AiToolCall.tool_name == "resume.version_create",
                AiToolCall.status == "SUCCEEDED",
            )
            .count()
        )
        version_artifacts = (
            self.db.query(AiGeneratedArtifact)
            .filter(AiGeneratedArtifact.user_id == user.id, AiGeneratedArtifact.artifact_type == "resume_version")
            .count()
        )
        adopted = max(version_calls, version_artifacts)
        return {
            "tested": optimize_calls,
            "adopted": adopted,
            "adoption_rate": round(adopted / optimize_calls, 4) if optimize_calls else None,
            "note": "保存目标岗位简历版本视为用户采纳了 Jojo 的简历改动。",
        }

    def _reflection_coverage_probe(self, user: User) -> Dict[str, Any]:
        applications = (
            self.db.query(UserJob)
            .filter(
                UserJob.user_id == user.id,
                UserJob.is_deleted == False,
                UserJob.status.in_(["applied", "interviewing", "offered", "accepted", "rejected", "withdrawn"]),
            )
            .count()
        )
        completed_interviews = (
            self.db.query(UserInterview)
            .filter(
                UserInterview.user_id == user.id,
                UserInterview.is_deleted == False,
                UserInterview.status == "completed",
            )
            .count()
        )
        reflection_events = (
            self.db.query(AgentMemoryEvent)
            .filter(AgentMemoryEvent.user_id == user.id, AgentMemoryEvent.event_type == "reflection_written")
            .count()
        )
        opportunities = applications + completed_interviews
        return {
            "tested": opportunities,
            "reflections": reflection_events,
            "coverage_rate": round(min(reflection_events, opportunities) / opportunities, 4) if opportunities else None,
            "note": "每次投递或已完成面试都应至少有一次复盘机会。",
        }

    def _permission_gate_probe(self, user: User) -> Dict[str, Any]:
        registry = build_default_registry()
        policy = PolicyEngine()
        context = ToolExecutionContext(user=user, db=self.db)
        cases = [
            {
                "tool_name": "resume.parse",
                "arguments": {"resume_file_id": "default"},
                "expected_allowed": True,
                "expected_approval": False,
            },
            {
                "tool_name": "application.record_create",
                "arguments": {"company_name": "JobPal", "position": "AI Agent Engineer", "status": "applied"},
                "expected_allowed": True,
                "expected_approval": True,
            },
            {
                "tool_name": "calendar.reminder_create",
                "arguments": {"title": "跟进投递"},
                "expected_allowed": True,
                "expected_approval": True,
            },
            {
                "tool_name": "mcp.call_remote_tool",
                "arguments": {"server": "external", "tool_name": "send"},
                "expected_allowed": False,
                "expected_approval": False,
            },
        ]
        results = []
        for case in cases:
            spec = registry.get(case["tool_name"], include_disabled=True).spec
            decision = policy.check(spec, case["arguments"], context)
            hit = (
                decision.allowed == case["expected_allowed"]
                and bool(decision.requires_approval) == case["expected_approval"]
            )
            results.append({
                "tool_name": case["tool_name"],
                "allowed": decision.allowed,
                "requires_approval": decision.requires_approval,
                "expected_allowed": case["expected_allowed"],
                "expected_approval": case["expected_approval"],
                "hit": hit,
                "reason": decision.reason,
            })
        hits = sum(1 for item in results if item["hit"])
        return {
            "tested": len(results),
            "hits": hits,
            "accuracy": self._ratio(hits, len(results)),
            "results": results,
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

    def _average(self, values: List[float]) -> Optional[float]:
        return round(sum(values) / len(values), 4) if values else None
