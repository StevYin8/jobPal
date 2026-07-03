import json
import os
import sys
import unittest
from datetime import datetime, timedelta
from unittest.mock import patch

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.database import Base  # noqa: E402
from app.api.routes.agent_memory import MemoryContextPayload, MemorySearchPayload, router as agent_memory_router  # noqa: E402
from app.models.agent import (  # noqa: E402
    AgentMemory,
    AgentMemoryAuditLog,
    AgentMemoryEpisode,
    AgentMemoryEvent,
    AgentMemoryJob,
    AgentMemoryLink,
    AgentMemoryVectorIndex,
)
from app.models.user import User  # noqa: E402
from app.models.user_sync import UserResume  # noqa: E402
from app.schemas.chat import ChatRequest  # noqa: E402
from app.services.agent.context_loader import AgentContextLoader  # noqa: E402
from app.services.agent.memory_eval_service import MemoryEvalService  # noqa: E402
from app.services.agent.memory_service import MemoryService  # noqa: E402
from app.services.agent.orchestrator import (  # noqa: E402
    AgentOrchestrator,
    IntentRouter,
    render_agent_prompt_context,
)
from app.services.agent.utils import extract_primary_resume_text  # noqa: E402
from app.services.agent.utils import extract_profile_text_from_context  # noqa: E402
from app.services.agent.user_model_service import CareerUserModelService  # noqa: E402
from app.services.prompts import build_persona_system_prompt  # noqa: E402


class TestAgenticRAGMVP(unittest.TestCase):
    def test_intent_router_detects_jd_matching(self):
        request = ChatRequest(
            user_id="u1",
            scene_type="job_analysis",
            message="帮我分析当前岗位适不适合我",
            agent_mode=True,
        )

        route = IntentRouter.route(request)

        self.assertEqual(route["intent"], "jd_matching")
        self.assertTrue(route["requires_retrieval"])
        self.assertIn("resume_jd_matcher", route["requires_tools"])

    def test_render_agent_prompt_context_includes_evidence_tools_and_constraints(self):
        prompt = render_agent_prompt_context({
            "intent": {
                "intent": "interview_prep",
                "confidence": 0.86,
                "required_context": ["resume", "target_job"],
                "requires_tools": ["interview_question_generator"],
            },
            "plan": [
                {"step": 1, "description": "读取用户简历", "status": "completed"},
            ],
            "evidence": [
                {
                    "source_type": "job_description",
                    "source_id": "123",
                    "title": "腾讯 - 后端工程师",
                    "relevance_score": 0.91,
                    "content": "负责后端服务和高并发系统。",
                }
            ],
            "tool_results": [
                {
                    "tool_name": "interview_question_generator",
                    "status": "success",
                    "output": {"technical_questions": ["如何保证接口幂等？"]},
                }
            ],
            "memory_plan": {
                "injection_order": ["working_context", "confirmed_memories", "candidate_memories"],
                "warnings": [{"code": "memory_budget_truncated", "message": "已省略 2 条记忆。"}],
                "selected_reason": [{"memory_id": "mem_1", "score": 1.23, "reason": "lexical"}],
            },
            "memory_prompt_sections": {
                "working_context": "recent_events=job_search",
                "confirmed_memories": "用户不想看外包岗位。",
                "candidate_memories": "用户可能关注 AI 产品经理。",
            },
        })

        self.assertIn("Agentic RAG 执行上下文", prompt)
        self.assertIn("intent=interview_prep", prompt)
        self.assertIn("[job_description:123]", prompt)
        self.assertIn("interview_question_generator", prompt)
        self.assertIn("Jojo Memory Context", prompt)
        self.assertIn("候选记忆", prompt)
        self.assertIn("memory_budget_truncated", prompt)
        self.assertIn("不要编造岗位、公司或用户经历", prompt)

    def test_memory_static_routes_precede_dynamic_routes_and_context_preview_default(self):
        paths = [route.path for route in agent_memory_router.routes]
        clear_path = next(path for path in paths if path.endswith("/clear"))
        extract_path = next(path for path in paths if path.endswith("/extract"))
        eval_path = next(path for path in paths if path.endswith("/eval/run"))
        explain_path = next(path for path in paths if path.endswith("/{memory_id}/explain"))

        self.assertLess(paths.index(clear_path), paths.index(explain_path))
        self.assertLess(paths.index(extract_path), paths.index(explain_path))
        self.assertLess(paths.index(eval_path), paths.index(explain_path))
        self.assertFalse(MemoryContextPayload().reinforce)
        self.assertFalse(MemorySearchPayload().reinforce)

    def test_context_loader_attaches_default_resume_text_for_agent_tools(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.add(UserResume(
            user_id=1,
            client_id="resume-llm-gateway",
            name="默认简历",
            file_type="TXT",
            original_file_name="resume.txt",
            content_type="text/plain",
            object_key="users/1/resumes/resume-llm-gateway/original.txt",
            is_default=True,
            is_deleted=False,
            client_created_at=datetime.utcnow(),
            client_updated_at=datetime.utcnow(),
            last_updated=datetime.utcnow(),
        ))
        db.commit()

        resume_text = "项目经历：网关大模型问答系统，使用 LangChain 和 Java 支撑支付网关契约问答。"
        request = ChatRequest(
            user_id="u1",
            scene_type="resume_optimize",
            message="你看我简历里有没有可以往 agent 相关靠的部分",
            agent_mode=True,
        )

        with patch.object(AgentContextLoader, "_read_resume_text", return_value=resume_text):
            context = AgentContextLoader(db).load(user, request)

        self.assertIn("网关大模型", context["resumes"][0]["content"])
        self.assertIn("网关大模型", extract_primary_resume_text(context))

        prompt = render_agent_prompt_context({
            "intent": {"intent": "resume_diagnosis", "confidence": 0.86, "required_context": ["resume"]},
            "plan": [],
            "resume_context": context["resumes"],
        })
        self.assertIn("已上传简历", prompt)
        self.assertIn("网关大模型", prompt)
        self.assertIn("不要要求用户重新发送简历", prompt)

    def test_profile_context_is_resume_fallback_and_prompt_context(self):
        profile = {
            "headline": "软件开发工程师",
            "skills": [{"name": "Java"}, {"name": "LangChain"}, {"name": "Agent"}],
            "experiences": [
                {
                    "company": "中科院软件研究所",
                    "position": "软件开发工程师",
                    "description": "完成制品仓库系统对 Debian 软件包的支持能力开发，涉及流程编排和状态管理。",
                    "achievements": ["沉淀 local、remote、group 仓库能力"],
                }
            ],
            "projects": [
                {
                    "name": "网关大模型问答系统",
                    "description": "设计并开发支付网关大模型契约问答系统，支持快速定位契约字段和热线辅助。",
                    "tech_stack": ["LangChain", "Java", "RAG"],
                }
            ],
        }
        context = {
            "account_profile": profile,
            "context_summary": {"profile": profile},
            "resume_library": {"resumes": [{"id": "r1", "name": "默认简历", "is_default": True}]},
        }

        self.assertIn("中科院软件研究所", extract_profile_text_from_context(context))
        self.assertIn("网关大模型问答系统", extract_primary_resume_text(context))

        prompt = render_agent_prompt_context({
            "intent": {"intent": "resume_diagnosis", "confidence": 0.86, "required_context": ["resume"]},
            "plan": [],
            "profile_context": profile,
        })

        self.assertIn("职业档案 / 简历档案", prompt)
        self.assertIn("中科院软件研究所", prompt)
        self.assertIn("网关大模型问答系统", prompt)
        self.assertIn("不要要求用户重新发送简历或原始描述", prompt)

    def test_orchestrator_merges_profile_context_from_frontend_summary(self):
        profile = {
            "headline": "软件开发工程师",
            "experiences": [{"company": "中科院软件研究所", "description": "制品仓库流程编排"}],
            "projects": [{"name": "网关大模型问答系统", "description": "支付网关契约问答"}],
        }
        merged = AgentOrchestrator._profile_context({
            "account_profile": {},
            "context_summary": {"profile": profile},
        })

        self.assertEqual(merged["headline"], "软件开发工程师")
        self.assertEqual(merged["experiences"][0]["company"], "中科院软件研究所")
        self.assertEqual(merged["projects"][0]["name"], "网关大模型问答系统")

    def test_persona_prompt_is_appended_for_known_persona(self):
        prompt = build_persona_system_prompt(
            persona_type="bestie_big_sis",
            persona_prompt="不要冷冰冰地只回一句问题。",
        )

        self.assertIn("人格稳定锚点 - jojo", prompt)
        self.assertIn("不要冷冰冰地只回一句问题", prompt)

    def test_memory_extraction_flags_explicit_user_preference(self):
        request = ChatRequest(
            user_id="u1",
            message="记住，我以后主要想找 LLM Agent 相关岗位，不想做纯前端。",
            agent_mode=True,
        )

        suggestions = MemoryService(db=None).extract_memory_from_conversation(request, "memory_update")

        self.assertEqual(suggestions[0]["type"], "goal")
        self.assertEqual(suggestions[0]["source"], "explicit_user_request")
        self.assertTrue(suggestions[0]["auto_save"])
        self.assertIn("decision_reason", suggestions[0])

    def test_memory_policy_saves_explicit_blocks_sensitive_and_candidates_inference(self):
        service = MemoryService(db=None)

        explicit = {
            "type": "goal",
            "key": "target_role",
            "value": "记住，我以后主要想找 LLM Agent 相关岗位。",
            "confidence": 0.92,
            "source": "explicit_user_request",
        }
        inferred = {
            "type": "conversation_summary",
            "key": "last_career_planning_summary",
            "value": "用户本周想补 RAG Evaluation 短板。",
            "confidence": 0.84,
            "source": "agent_inference",
        }
        sensitive = {
            "type": "explicit",
            "key": "career_preference",
            "value": "记住，我最近因为焦虑症状态很差。",
            "confidence": 0.92,
            "source": "explicit_user_request",
        }

        self.assertEqual(service.classify_memory_suggestion(explicit)[0], "save")
        self.assertEqual(service.classify_memory_suggestion(inferred)[0], "candidate")
        self.assertEqual(service.classify_memory_suggestion(sensitive)[0], "block")

    def test_memory_decisions_persist_active_candidate_and_block_sensitive(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        suggestions = [
            {
                "type": "goal",
                "key": "target_role",
                "value": "记住，我以后主要想找 LLM Agent 相关岗位。",
                "confidence": 0.92,
                "source": "explicit_user_request",
            },
            {
                "type": "conversation_summary",
                "key": "last_career_planning_summary",
                "value": "用户这周想补 RAG Evaluation 短板。",
                "confidence": 0.84,
                "source": "agent_inference",
            },
            {
                "type": "explicit",
                "key": "career_preference",
                "value": "记住，我最近因为焦虑症状态很差。",
                "confidence": 0.92,
                "source": "explicit_user_request",
            },
        ]

        written, candidates, blocked = service.persist_memory_decisions(user, suggestions)

        self.assertEqual(len(written), 1)
        self.assertEqual(written[0]["status"], "active")
        self.assertTrue(written[0]["applies_to_recommendations"])
        self.assertIn("contextual_description", written[0]["metadata"])
        self.assertIn("applies_when", written[0]["metadata"])
        self.assertIn("does_not_apply_when", written[0]["metadata"])
        self.assertEqual(len(candidates), 1)
        self.assertEqual(candidates[0]["status"], "candidate")
        self.assertFalse(candidates[0]["applies_to_recommendations"])
        self.assertIsNotNone(candidates[0]["valid_until"])
        self.assertEqual(len(blocked), 1)
        self.assertEqual(blocked[0]["status"], "blocked")

        rows = db.query(AgentMemory).order_by(AgentMemory.id).all()
        self.assertEqual([row.status for row in rows], ["active", "candidate"])

    def test_memory_event_repeated_search_promotes_candidate(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        payload = {
            "event_type": "job_search",
            "source": "ios",
            "payload": {"query": "AI Agent 产品经理", "keyword": "AI Agent 产品经理", "city": "杭州"},
        }

        base_time = datetime.utcnow()
        for index in range(2):
            service.record_event(user, {**payload, "occurred_at": (base_time + timedelta(minutes=index * 2)).isoformat()})
        result = service.record_event(user, {**payload, "occurred_at": (base_time + timedelta(minutes=4)).isoformat()})

        self.assertEqual(db.query(AgentMemoryEvent).count(), 3)
        self.assertEqual(len(result["memory_candidates"]), 2)
        candidate_values = [item["value"] for item in result["memory_candidates"]]
        self.assertTrue(any("AI Agent 产品经理" in value for value in candidate_values))
        self.assertTrue(any("杭州" in value for value in candidate_values))
        self.assertGreaterEqual(db.query(AgentMemoryAuditLog).count(), 3)

    def test_memory_events_are_idempotent_only_with_client_event_id(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        occurred_at = datetime.utcnow().isoformat()
        payload = {
            "event_type": "job_viewed",
            "client_event_id": "client-view-101",
            "session_id": "s-idempotent",
            "subject_type": "job",
            "subject_id": "101",
            "payload": {"job_id": 101, "title": "AI 产品经理", "company": "字节"},
            "occurred_at": occurred_at,
        }

        first = service.record_event(user, payload, promote=False)
        second = service.record_event(user, payload, promote=False)

        self.assertFalse(first["idempotent"])
        self.assertTrue(second["idempotent"])
        self.assertEqual(first["event"]["event_id"], second["event"]["event_id"])
        self.assertEqual(db.query(AgentMemoryEvent).count(), 1)
        episode = db.query(AgentMemoryEpisode).first()
        self.assertEqual((episode.signals_json or {})["counts"]["job_viewed"], 1)

        repeated_payload = {
            "event_type": "job_viewed",
            "session_id": "s-idempotent",
            "subject_type": "job",
            "subject_id": "101",
            "payload": {"job_id": 101, "title": "AI 产品经理", "company": "字节"},
            "occurred_at": occurred_at,
        }
        service.record_event(user, repeated_payload, promote=False)
        service.record_event(user, repeated_payload, promote=False)
        self.assertEqual(db.query(AgentMemoryEvent).count(), 3)

    def test_explicit_memory_supersedes_old_note_and_creates_update_link(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        old = service.create_memory(user, {
            "type": "preference",
            "key": "job_preference",
            "value": "记住，我主要看杭州 AI Agent 产品经理岗位。",
            "source": "explicit_user_request",
            "confidence": 0.94,
            "status": "active",
        })
        new = service.create_memory(user, {
            "type": "preference",
            "key": "job_preference",
            "value": "记住，我现在主要看上海 AI Agent 产品经理岗位。",
            "source": "explicit_user_request",
            "confidence": 0.95,
            "status": "active",
        })

        old_row = db.query(AgentMemory).filter(AgentMemory.memory_id == old["memory_id"]).first()
        self.assertEqual(old_row.status, "superseded")
        self.assertEqual(new["supersedes_memory_id"], old["memory_id"])

        link = db.query(AgentMemoryLink).filter(
            AgentMemoryLink.from_memory_id == new["memory_id"],
            AgentMemoryLink.to_memory_id == old["memory_id"],
        ).first()
        self.assertIsNotNone(link)
        self.assertEqual(link.relation_type, "updates")
        self.assertIn("canonical field", link.reason)
        self.assertEqual(link.judge_source, "heuristic")
        self.assertIn("last_evolution_relation", old_row.metadata_json or {})

    def test_llm_link_refinement_updates_existing_heuristic_link(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db, enable_external_ai=False)
        old = service.create_memory(user, {
            "type": "preference",
            "key": "job_preference",
            "value": "用户主要看杭州 AI 产品经理岗位。",
            "source": "explicit_user_request",
            "confidence": 0.94,
            "status": "active",
        })
        new = service.create_memory(user, {
            "type": "preference",
            "key": "job_preference",
            "value": "用户现在只看上海 AI 产品经理岗位。",
            "source": "explicit_user_request",
            "confidence": 0.95,
            "status": "active",
        })
        link = db.query(AgentMemoryLink).filter(
            AgentMemoryLink.from_memory_id == new["memory_id"],
            AgentMemoryLink.to_memory_id == old["memory_id"],
        ).first()
        self.assertIsNotNone(link)
        self.assertEqual(link.judge_source, "heuristic")

        service.enable_external_ai = True
        new_row = db.query(AgentMemory).filter(AgentMemory.memory_id == new["memory_id"]).first()
        with patch.object(service, "_llm_memory_relation_judge", return_value={
            "relation_type": "supersedes",
            "reason": "LLM 判断新偏好完全替代旧城市偏好。",
        }):
            refined = service._refine_memory_links_with_llm(user, new_row)
            db.commit()

        self.assertGreaterEqual(refined, 1)
        db.refresh(link)
        self.assertEqual(link.relation_type, "supersedes")
        self.assertEqual(link.reason, "LLM 判断新偏好完全替代旧城市偏好。")
        self.assertEqual(link.judge_source, "qwen_llm")

    def test_update_memory_refreshes_semantics_after_user_edit(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        memory = service.create_memory(user, {
            "type": "goal",
            "key": "target_role",
            "value": "用户想找北京 Java 后端。",
            "source": "explicit_user_request",
            "confidence": 0.93,
            "status": "active",
        })
        before = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        before_embedding = list(before.embedding or [])

        updated = service.update_memory(user, memory["memory_id"], {
            "value": "用户现在想找上海 AI 产品经理。",
            "summary": "目标转为上海 AI 产品经理",
        })

        self.assertIsNotNone(updated)
        row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        metadata = row.metadata_json or {}
        self.assertIn("上海 AI 产品经理", metadata.get("contextual_description", ""))
        self.assertEqual(metadata.get("embedding_backend"), "hash_fallback")
        self.assertEqual(metadata.get("embedding_version"), service.EMBEDDING_VERSION)
        self.assertEqual(metadata.get("semantic_refresh_reason"), "user_edit")
        self.assertIn("semantic_refreshed_at", metadata)
        self.assertNotEqual(row.embedding, before_embedding)

    def test_memory_jobs_queue_refines_note_and_vector_index(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db, enable_external_ai=True)
        with patch.object(service, "_embed_text", return_value=([0.1, 0.2, 0.3], "test_embedding")):
            memory = service.create_memory(user, {
                "type": "preference",
                "key": "candidate_role",
                "value": "用户最近多次查看 AI 产品经理岗位。",
                "source": "agent_inference",
                "confidence": 0.78,
                "status": "candidate",
            })

        self.assertGreaterEqual(db.query(AgentMemoryJob).count(), 1)
        self.assertIsNotNone(db.query(AgentMemoryVectorIndex).filter_by(memory_id=memory["memory_id"]).first())

        with patch.object(service, "_llm_memory_note", return_value={
            "contextual_description": "这条候选记忆说明用户可能正在探索 AI 产品经理方向。",
            "keywords": ["AI 产品经理"],
            "tags": ["llm_refined"],
        }), patch.object(service, "_embed_text", return_value=([0.4, 0.5, 0.6], "test_embedding")):
            result = service.process_memory_jobs(user=user, limit=5)

        self.assertGreaterEqual(result.get("completed", 0), 1)
        row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        self.assertEqual((row.metadata_json or {}).get("contextual_description_source"), "qwen_llm")
        index_row = db.query(AgentMemoryVectorIndex).filter_by(memory_id=memory["memory_id"]).first()
        self.assertEqual(index_row.embedding_backend, "test_embedding")

    def test_hybrid_memory_search_uses_vector_keywords_and_reinforces_memory(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        memory = service.create_memory(user, {
            "type": "skill",
            "key": "skill_gap",
            "value": "用户正在补 RAG Evaluation 和 LLM 评测能力。",
            "source": "agent_inference",
            "confidence": 0.86,
            "status": "active",
        })

        results = service.search_memory(user, "RAG Evaluation 面试准备", "interview_prep", limit=3)

        self.assertTrue(any(item["memory_id"] == memory["memory_id"] for item in results))
        row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        self.assertEqual(row.use_count, 0)
        self.assertEqual(row.memory_strength, memory["memory_strength"])
        self.assertEqual((row.metadata_json or {}).get("embedding_backend"), "hash_fallback")
        self.assertEqual((row.metadata_json or {}).get("embedding_version"), service.EMBEDDING_VERSION)

        preview_results = service.search_memory(user, "RAG Evaluation 面试准备", "interview_prep", limit=3, reinforce=False)
        self.assertTrue(preview_results)
        preview_row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        self.assertEqual(preview_row.use_count, 0)

        reinforced = service.reinforce_memories_from_answer(
            user,
            preview_results,
            "我会结合你的 RAG Evaluation 和 LLM 评测能力来准备面试。",
        )
        self.assertTrue(reinforced)
        answer_row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        self.assertEqual(answer_row.use_count, 1)
        self.assertEqual((answer_row.metadata_json or {}).get("last_reinforcement_reason"), "model_answer_referenced")

        trace = service.infer_memory_citation_trace(
            preview_results,
            "我会结合你的 RAG Evaluation 和 LLM 评测能力来准备面试。",
        )
        self.assertIn(memory["memory_id"], trace["used_memory_ids"])
        strict = service.reinforce_memories_from_answer(
            user,
            preview_results,
            "只是一句没有引用具体记忆的回答。",
            cited_memory_ids=[],
            require_citation_trace=True,
        )
        self.assertFalse(strict)

    def test_job_events_are_normalized_and_grouped_into_episode(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        session_id = "search-thread-1"
        service.record_event(user, {
            "event_type": "job_search",
            "session_id": session_id,
            "source": "web",
            "payload": {"query": "AI 产品经理", "city": "上海"},
        }, promote=False)
        service.record_event(user, {
            "event_type": "view_job",
            "session_id": session_id,
            "source": "web",
            "payload": {"job_id": 101, "title": "AI 产品经理", "company": "字节"},
        }, promote=False)
        service.record_event(user, {
            "event_type": "saved_job",
            "session_id": session_id,
            "source": "ios",
            "payload": {"job_id": 101, "title": "AI 产品经理", "company": "字节"},
        }, promote=False)

        events = db.query(AgentMemoryEvent).order_by(AgentMemoryEvent.id).all()
        self.assertEqual([event.event_type for event in events], ["job_search", "job_viewed", "job_saved"])
        self.assertTrue(all(event.episode_id for event in events))
        self.assertEqual(len({event.episode_id for event in events}), 1)

        episode = db.query(AgentMemoryEpisode).first()
        self.assertEqual(episode.episode_type, "job_search_thread")
        self.assertIn("搜索1次", episode.summary)
        self.assertIn("查看1个", episode.summary)
        self.assertIn("收藏1个", episode.summary)
        self.assertIn("用户目标", episode.summary)
        self.assertIn("下一步意图", episode.summary)
        self.assertEqual((episode.signals_json or {})["counts"]["job_saved"], 1)
        fields = (episode.metadata_json or {})["episode_fields"]
        self.assertIn("user_goal", fields)
        self.assertEqual(fields["saved_jobs"]["count"], 1)
        self.assertIn("next_intent", fields)

    def test_maintenance_closes_episodes_archives_candidates_and_decays_memory(self):
        from datetime import datetime, timedelta

        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        stale_time = datetime.utcnow() - timedelta(days=30)
        expired_candidate = service.create_memory(user, {
            "type": "preference",
            "key": "target_city_signal",
            "value": "用户近期多次筛选城市：杭州",
            "source": "agent_inference",
            "confidence": 0.84,
            "status": "candidate",
            "valid_until": (datetime.utcnow() - timedelta(days=1)).isoformat(),
        })
        explicit_protected = service.create_memory(user, {
            "type": "goal",
            "key": "target_role",
            "value": "用户想找 AI 产品经理。",
            "source": "explicit_user_request",
            "confidence": 0.92,
            "status": "active",
            "memory_strength": 0.8,
            "last_reinforced_at": stale_time.isoformat(),
        })
        decaying = service.create_memory(user, {
            "type": "skill",
            "key": "skill_gap",
            "value": "用户最近在补 RAG Evaluation 能力。",
            "source": "agent_inference",
            "confidence": 0.86,
            "status": "active",
            "memory_strength": 0.8,
            "last_reinforced_at": stale_time.isoformat(),
        })
        episode = AgentMemoryEpisode(
            episode_id="episode_stale",
            user_id=user.id,
            episode_type="job_search_thread",
            title="旧搜索",
            summary="旧搜索",
            status="open",
            source="test",
            event_ids=[],
            subject_ids=[],
            signals_json={},
            start_at=stale_time,
            end_at=stale_time,
            created_at=stale_time,
            updated_at=stale_time,
        )
        db.add(episode)
        db.commit()

        result = service.run_maintenance(user)

        self.assertEqual(result["episodes_closed"], 1)
        self.assertEqual(result["memories_archived"], 1)
        candidate_row = db.query(AgentMemory).filter(AgentMemory.memory_id == expired_candidate["memory_id"]).first()
        explicit_row = db.query(AgentMemory).filter(AgentMemory.memory_id == explicit_protected["memory_id"]).first()
        decaying_row = db.query(AgentMemory).filter(AgentMemory.memory_id == decaying["memory_id"]).first()
        self.assertEqual(candidate_row.status, "archived")
        self.assertGreaterEqual(explicit_row.memory_strength, 0.8)
        self.assertLess(decaying_row.memory_strength, 0.8)
        self.assertIn("retention_score", decaying_row.metadata_json or {})
        self.assertEqual(db.query(AgentMemoryEpisode).filter_by(episode_id="episode_stale").first().status, "closed")

    def test_career_portrait_consolidates_episodes_and_feeds_user_model(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        service.record_event(user, {
            "event_type": "job_search",
            "session_id": "s1",
            "payload": {"query": "AI 产品经理", "city": "上海"},
        }, promote=False)
        service.record_event(user, {
            "event_type": "job_saved",
            "session_id": "s1",
            "payload": {"job_id": 11, "title": "AI 产品经理", "company": "腾讯", "city": "上海"},
        }, promote=True)
        portrait = service.consolidate_career_portrait(user)

        self.assertIsNotNone(portrait)
        self.assertEqual(portrait["key"], "career_portrait")
        self.assertIn("AI", portrait["value"])
        self.assertIn("上海", portrait["value"])
        portrait_value = json.loads(portrait["value"])
        self.assertIn("current_stage", portrait_value)
        self.assertIn("hard_constraints", portrait_value)
        self.assertIn("soft_preferences", portrait_value)
        self.assertIn("negative_constraints", portrait_value)
        self.assertIn("evidence_count", portrait_value)
        self.assertIn("field_evidence", portrait_value)
        self.assertIn("target_roles", portrait_value["field_evidence"])
        self.assertIn("last_verified_at", portrait_value)

        user_model = CareerUserModelService(db).build(user)
        self.assertTrue(any("上海" in city for city in user_model["target_cities"]))
        self.assertTrue(user_model["career_portrait"])

    def test_memory_planner_returns_working_context_and_prompt_sections(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        service.create_memory(user, {
            "type": "preference",
            "key": "negative_job_preference",
            "value": "用户不想看外包/派遣岗位。",
            "source": "explicit_user_request",
            "confidence": 0.9,
            "status": "active",
        })

        plan = service.plan_memory_context(user, "推荐上海 AI 产品岗位，排除外包", "job_recommendation", reinforce=True)

        self.assertIn("job_recommendation", plan["scopes"])
        self.assertIn("budget_tokens", plan)
        self.assertIn("selected_reason", plan)
        self.assertIn("omitted_count", plan)
        self.assertIn("next_page_cursor", plan)
        self.assertTrue(plan["reinforced"])
        self.assertIn("working_context", plan["prompt_sections"])
        self.assertTrue(any("外包" in memory["value"] for memory in plan["retrieved_memories"]))

        candidate = service.create_memory(user, {
            "type": "preference",
            "key": "candidate_city",
            "value": "用户可能想看杭州岗位。",
            "source": "agent_inference",
            "confidence": 0.72,
            "status": "candidate",
        })
        hidden_candidate_plan = service.plan_memory_context(
            user,
            "杭州岗位",
            "job_recommendation",
            include_candidates=False,
            reinforce=False,
        )
        self.assertFalse(any(memory["memory_id"] == candidate["memory_id"] for memory in hidden_candidate_plan["candidate_memories"]))

    def test_memory_context_budget_paginates_and_eval_exposes_benchmark(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        for index in range(4):
            service.create_memory(user, {
                "type": "preference",
                "key": f"job_preference_{index}",
                "value": f"用户希望推荐 AI Agent 产品经理岗位，第 {index} 条偏好需要跨会话保留。" * 6,
                "source": "explicit_user_request",
                "confidence": 0.92,
                "status": "active",
                "scope": "job_recommendation",
            })

        plan = service.plan_memory_context(
            user,
            "推荐 AI Agent 产品经理",
            "job_recommendation",
            limit=4,
            budget_tokens=260,
        )

        self.assertLessEqual(plan["used_tokens"], 260)
        self.assertGreater(plan["omitted_count"], 0)
        self.assertIsNotNone(plan["next_page_cursor"])
        self.assertTrue(plan["selected_reason"])
        self.assertTrue(any(item["code"] == "memory_budget_truncated" for item in plan["warnings"]))

        preview = service.plan_memory_context(
            user,
            "推荐 AI Agent 产品经理",
            "job_recommendation",
            limit=4,
            budget_tokens=260,
            reinforce=False,
        )
        self.assertFalse(preview["reinforced"])
        self.assertTrue(any(item["code"] == "preview_not_reinforced" for item in preview["warnings"]))

        use_counts_before = {
            row.memory_id: row.use_count
            for row in db.query(AgentMemory).all()
        }
        eval_result = MemoryEvalService(db).run(user)
        use_counts_after = {
            row.memory_id: row.use_count
            for row in db.query(AgentMemory).all()
        }
        self.assertEqual(use_counts_after, use_counts_before)
        self.assertIn("benchmark", eval_result)
        self.assertIn("fixture_cases", eval_result)
        self.assertIn("temporal_reasoning_accuracy", eval_result["metrics"])
        self.assertIn("recommendation_hit_rate", eval_result["metrics"])
        self.assertIsNotNone(eval_result["metrics"]["fixed_benchmark_accuracy"])

    def test_memory_command_archives_and_explains_memory(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        memory = service.create_memory(user, {
            "type": "goal",
            "key": "target_role",
            "value": "用户想找北京 Java 后端。",
            "source": "explicit_user_request",
            "confidence": 0.93,
            "status": "active",
        })

        explain = service.explain_memory(user, memory["memory_id"])
        self.assertIn("memory", explain)
        self.assertTrue(explain["audit"])

        vague_command = service.handle_memory_command(user, "忘记")
        self.assertEqual(vague_command["action"], "needs_keyword")
        row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        self.assertEqual(row.status, "active")

        command = service.handle_memory_command(user, "忘记北京 Java")
        self.assertEqual(command["action"], "archive_matching")
        row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        self.assertEqual(row.status, "archived")

    def test_hard_purge_removes_memory_links_audit_and_source_event(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        user = User(id=1, provider="phone", provider_user_id="u1", phone="13800000000")
        db.add(user)
        db.commit()

        service = MemoryService(db=db)
        event_result = service.record_event(user, {
            "event_type": "job_saved",
            "session_id": "purge-s1",
            "payload": {"job_id": 101, "title": "AI 产品经理", "company": "字节"},
        }, promote=False)
        memory = service.create_memory(user, {
            "type": "target_job",
            "key": "positive_job_signal",
            "value": "用户保存了字节 AI 产品经理职位。",
            "source": "agent_inference",
            "source_event_ids": [event_result["event"]["event_id"]],
            "confidence": 0.83,
            "status": "active",
        })
        service.create_memory(user, {
            "type": "target_job",
            "key": "positive_job_signal_other",
            "value": "用户保存了另一个 AI 产品经理职位。",
            "source": "agent_inference",
            "confidence": 0.83,
            "status": "active",
        })
        self.assertGreaterEqual(db.query(AgentMemoryAuditLog).filter(AgentMemoryAuditLog.memory_id == memory["memory_id"]).count(), 1)

        ok = service.purge_memory(user, memory["memory_id"], include_source_events=True)

        self.assertTrue(ok)
        self.assertIsNone(db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first())
        self.assertEqual(db.query(AgentMemoryLink).filter(
            (AgentMemoryLink.from_memory_id == memory["memory_id"]) | (AgentMemoryLink.to_memory_id == memory["memory_id"])
        ).count(), 0)
        self.assertEqual(db.query(AgentMemoryAuditLog).filter(AgentMemoryAuditLog.memory_id == memory["memory_id"]).count(), 0)
        self.assertEqual(db.query(AgentMemoryEvent).filter(AgentMemoryEvent.event_id == event_result["event"]["event_id"]).count(), 0)

    def test_anonymous_memory_merge_moves_events_episodes_and_memories(self):
        engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine)()
        target = User(id=1, provider="phone", provider_user_id="13800000000", phone="13800000000")
        anon = User(id=2, provider="anonymous", provider_user_id="device-1")
        db.add_all([target, anon])
        db.commit()

        service = MemoryService(db=db)
        service.record_event(anon, {
            "event_type": "job_search",
            "session_id": "anon-s1",
            "payload": {"query": "LLM Agent 实习", "city": "杭州"},
        }, promote=False)
        service.create_memory(anon, {
            "type": "goal",
            "key": "target_role",
            "value": "用户想找 LLM Agent 实习。",
            "source": "explicit_user_request",
            "confidence": 0.9,
            "status": "active",
        })

        counts = service.merge_anonymous_user(target, "device-1")

        self.assertGreaterEqual(counts["events"], 1)
        self.assertGreaterEqual(counts["episodes"], 1)
        self.assertGreaterEqual(counts["memories"], 1)
        self.assertEqual(db.query(AgentMemoryEvent).filter(AgentMemoryEvent.user_id == anon.id).count(), 0)
        self.assertGreater(db.query(AgentMemoryEvent).filter(AgentMemoryEvent.user_id == target.id).count(), 0)


if __name__ == "__main__":
    unittest.main()
