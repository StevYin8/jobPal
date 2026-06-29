import json
import os
import sys
import unittest

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.database import Base  # noqa: E402
from app.models.agent import AgentMemory, AgentMemoryAuditLog, AgentMemoryEpisode, AgentMemoryEvent, AgentMemoryLink  # noqa: E402
from app.models.user import User  # noqa: E402
from app.schemas.chat import ChatRequest  # noqa: E402
from app.services.agent.memory_eval_service import MemoryEvalService  # noqa: E402
from app.services.agent.memory_service import MemoryService  # noqa: E402
from app.services.agent.orchestrator import (  # noqa: E402
    IntentRouter,
    render_agent_prompt_context,
)
from app.services.agent.user_model_service import CareerUserModelService  # noqa: E402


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
        })

        self.assertIn("Agentic RAG 执行上下文", prompt)
        self.assertIn("intent=interview_prep", prompt)
        self.assertIn("[job_description:123]", prompt)
        self.assertIn("interview_question_generator", prompt)
        self.assertIn("不要编造岗位、公司或用户经历", prompt)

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

        service.record_event(user, payload)
        service.record_event(user, payload)
        result = service.record_event(user, payload)

        self.assertEqual(db.query(AgentMemoryEvent).count(), 3)
        self.assertEqual(len(result["memory_candidates"]), 2)
        candidate_values = [item["value"] for item in result["memory_candidates"]]
        self.assertTrue(any("AI Agent 产品经理" in value for value in candidate_values))
        self.assertTrue(any("杭州" in value for value in candidate_values))
        self.assertGreaterEqual(db.query(AgentMemoryAuditLog).count(), 3)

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
        self.assertIn("last_evolution_relation", old_row.metadata_json or {})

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
        self.assertEqual(row.use_count, 1)
        self.assertGreater(row.memory_strength, memory["memory_strength"])

        preview_results = service.search_memory(user, "RAG Evaluation 面试准备", "interview_prep", limit=3, reinforce=False)
        self.assertTrue(preview_results)
        preview_row = db.query(AgentMemory).filter(AgentMemory.memory_id == memory["memory_id"]).first()
        self.assertEqual(preview_row.use_count, 1)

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

        plan = service.plan_memory_context(user, "推荐上海 AI 产品岗位，排除外包", "job_recommendation")

        self.assertIn("job_recommendation", plan["scopes"])
        self.assertIn("budget_tokens", plan)
        self.assertIn("selected_reason", plan)
        self.assertIn("omitted_count", plan)
        self.assertIn("next_page_cursor", plan)
        self.assertTrue(plan["reinforced"])
        self.assertIn("working_context", plan["prompt_sections"])
        self.assertTrue(any("外包" in memory["value"] for memory in plan["retrieved_memories"]))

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
