import os
import sys
import unittest
from datetime import datetime
from unittest.mock import patch

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.database import Base  # noqa: E402
from app.models.agent import AgentTask  # noqa: E402
from app.models.user import User  # noqa: E402
from app.schemas.chat import ChatRequest  # noqa: E402
from app.services.agent.career_planning_engine import CareerPlanningEngine  # noqa: E402
from app.services.agent.intent_router import IntentRouter  # noqa: E402
from app.services.agent.recommendation_service import RecommendationService  # noqa: E402


def make_db():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    Base.metadata.create_all(engine)
    return sessionmaker(bind=engine)()


def make_user(db, user_id=1):
    user = User(id=user_id, provider="phone", provider_user_id=f"u{user_id}", phone=f"1380000000{user_id}")
    db.add(user)
    db.commit()
    return user


class TestCareerPlanningEngine(unittest.TestCase):
    def test_should_plan_only_runs_memory_update_for_career_related_changes(self):
        career_request = ChatRequest(
            user_id="u1",
            message="记住，我以后主要找 AI Agent 岗位",
            agent_mode=True,
        )
        unrelated_request = ChatRequest(
            user_id="u1",
            message="忘记刚才那句话",
            agent_mode=True,
        )

        self.assertTrue(CareerPlanningEngine.should_plan("memory_update", career_request))
        self.assertFalse(CareerPlanningEngine.should_plan("memory_update", unrelated_request))
        self.assertEqual(IntentRouter.route(ChatRequest(
            user_id="u1",
            message="帮我找工作",
            agent_mode=True,
        ))["intent"], "career_planning")

    def test_builds_full_task_graph_from_profile_fallback_and_persists_next_action(self):
        db = make_db()
        user = make_user(db)
        request = ChatRequest(
            user_id="u1",
            scene_type="career_planning",
            message="帮我找 AI Agent Engineer 工作",
            agent_mode=True,
        )
        route = IntentRouter.route(request)
        context = {
            "account_profile": {
                "headline": "软件开发工程师",
                "skills": [{"name": "Python"}, {"name": "RAG"}, {"name": "LangGraph"}],
                "projects": [
                    {
                        "name": "Agent 求职助手",
                        "description": "用 RAG 和工具调用做职位匹配与投递建议。",
                    }
                ],
                "experiences": [
                    {
                        "company": "中科院软件研究所",
                        "position": "软件开发工程师",
                        "description": "负责流程编排和状态管理。",
                    }
                ],
            },
            "context_summary": {},
            "resume_library": {"resumes": []},
            "resumes": [],
            "saved_jobs": [],
            "user_jobs": [],
            "interviews": [],
            "job_intention": {},
        }
        user_model = {
            "stage": "exploring",
            "target_roles": ["AI Agent Engineer"],
            "target_cities": ["上海"],
            "skills": ["Python", "RAG", "LangGraph"],
            "negative_preferences": [],
        }

        plan = CareerPlanningEngine(db).build(
            user=user,
            request=request,
            route=route,
            context=context,
            user_model=user_model,
            memories=[],
            evidence=[],
            tool_results=[],
        )

        self.assertEqual(plan["career_state"]["resume_source"], "career_profile")
        self.assertTrue(plan["career_state"]["resume_ready"])
        self.assertEqual(plan["current_task"]["task_id"], "resume.targeted_version")
        self.assertGreaterEqual(len(plan["task_graph"]["nodes"]), 40)
        phases = {item["phase"] for item in plan["task_graph"]["phase_summary"]}
        self.assertTrue({"Career Positioning", "Resume", "Skill", "Portfolio", "Job Search", "Interview", "Offer", "Reflection"}.issubset(phases))
        self.assertTrue(any(edge["to"] == "resume.targeted_version" for edge in plan["task_graph"]["edges"]))
        tool_names = [item["tool_name"] for item in plan["execution_plan"]["steps"]]
        self.assertIn("resume_optimizer", tool_names)
        self.assertIn("skill_gap_analyzer", tool_names)

        row = db.query(AgentTask).filter_by(task_id="jojo_career_next_action_u1").first()
        self.assertIsNotNone(row)
        self.assertEqual(row.source, "jojo_career_planning_engine")
        self.assertEqual((row.metadata_json or {})["current_task"]["task_id"], "resume.targeted_version")

    def test_missing_resume_blocks_resume_collection_before_matching(self):
        db = make_db()
        user = make_user(db)
        request = ChatRequest(
            user_id="u1",
            scene_type="career_planning",
            message="帮我找 AI Agent Engineer 工作",
            agent_mode=True,
        )
        route = IntentRouter.route(request)
        context = {
            "account_profile": {},
            "context_summary": {},
            "resume_library": {"resumes": []},
            "resumes": [],
            "saved_jobs": [],
            "user_jobs": [],
            "interviews": [],
            "job_intention": {},
        }
        user_model = {
            "stage": "exploring",
            "target_roles": ["AI Agent Engineer"],
            "target_cities": ["上海"],
            "skills": [],
        }

        plan = CareerPlanningEngine(db).build(
            user=user,
            request=request,
            route=route,
            context=context,
            user_model=user_model,
            memories=[],
            evidence=[],
            tool_results=[],
        )

        self.assertFalse(plan["career_state"]["resume_ready"])
        self.assertEqual(plan["current_task"]["task_id"], "resume.collect_source")
        self.assertEqual(plan["current_task"]["status"], "BLOCKED")
        self.assertIn("resume_or_profile", plan["execution_plan"]["missing_inputs"])
        self.assertTrue(plan["execution_plan"]["user_confirmation_required"])

    def test_jd_matching_uses_retrieved_job_evidence_as_target_jd(self):
        db = make_db()
        user = make_user(db)
        request = ChatRequest(
            user_id="u1",
            scene_type="job_analysis",
            message="这个岗位适不适合我",
            agent_mode=True,
        )
        route = IntentRouter.route(request)
        context = {
            "account_profile": {
                "headline": "AI Agent Engineer",
                "skills": [{"name": "Python"}, {"name": "RAG"}],
                "projects": [{"name": "RAG Agent", "description": "检索增强和工具调用。"}],
            },
            "context_summary": {},
            "resume_library": {"resumes": []},
            "resumes": [],
            "saved_jobs": [],
            "user_jobs": [],
            "interviews": [],
            "job_intention": {},
        }
        evidence = [
            {
                "source_type": "job_description",
                "source_id": "job-1",
                "title": "AI Agent Engineer",
                "content": "负责 Agent workflow、RAG、工具调用和评测。",
                "relevance_score": 0.91,
            }
        ]

        plan = CareerPlanningEngine(db).build(
            user=user,
            request=request,
            route=route,
            context=context,
            user_model={"target_roles": ["AI Agent Engineer"], "target_cities": ["上海"], "skills": ["Python", "RAG"]},
            memories=[],
            evidence=evidence,
            tool_results=[],
        )

        self.assertEqual(plan["career_state"]["career_stage"], "Job Search")
        self.assertTrue(plan["career_state"]["target_jd_ready"])
        self.assertEqual(plan["current_task"]["task_id"], "match.resume_jd_score")
        self.assertNotIn("target_jd", plan["execution_plan"]["missing_inputs"])

    def test_interview_state_takes_priority_over_resume_and_search(self):
        db = make_db()
        user = make_user(db)
        request = ChatRequest(
            user_id="u1",
            scene_type="career_planning",
            message="下一步我该准备什么",
            agent_mode=True,
        )
        route = IntentRouter.route(request)
        context = {
            "account_profile": {
                "headline": "AI Engineer",
                "projects": [{"name": "RAG Agent", "description": "用工具调用处理 JD 匹配。"}],
            },
            "context_summary": {},
            "resume_library": {"resumes": []},
            "resumes": [],
            "saved_jobs": [],
            "user_jobs": [{"company": "OpenAI", "position": "AI Engineer", "status": "interviewing"}],
            "interviews": [
                {
                    "company": "OpenAI",
                    "position": "AI Engineer",
                    "type": "technical",
                    "date": datetime.utcnow().isoformat(),
                    "status": "scheduled",
                    "feedback": "",
                }
            ],
            "job_intention": {},
        }
        user_model = {
            "stage": "interviewing",
            "target_roles": ["AI Engineer"],
            "target_cities": ["Remote"],
            "skills": ["RAG"],
        }

        plan = CareerPlanningEngine(db).build(
            user=user,
            request=request,
            route=route,
            context=context,
            user_model=user_model,
            memories=[],
            evidence=[],
            tool_results=[],
        )

        self.assertEqual(plan["career_state"]["career_stage"], "Interview")
        self.assertEqual(plan["current_task"]["task_id"], "interview.jd_deep_dive")
        self.assertEqual(plan["current_task"]["status"], "RUNNING")
        tool_names = [item["tool_name"] for item in plan["execution_plan"]["steps"]]
        self.assertIn("jd_parser", tool_names)
        self.assertIn("interview_generator", tool_names)

    def test_completed_cpe_next_action_is_not_reopened_for_same_task(self):
        db = make_db()
        user = make_user(db)
        db.add(AgentTask(
            task_id="jojo_career_next_action_u1",
            user_id=user.id,
            task_type="career_next_action",
            title="生成目标岗位简历版本",
            description="用户已经手动完成了这一步",
            status="done",
            priority="high",
            source="jojo_career_planning_engine",
            metadata_json={
                "engine": "career_task_graph_v1",
                "current_task": {"task_id": "resume.targeted_version"},
            },
            created_at=datetime.utcnow(),
            updated_at=datetime.utcnow(),
        ))
        db.commit()

        request = ChatRequest(
            user_id="u1",
            scene_type="career_planning",
            message="帮我找 AI Agent Engineer 工作",
            agent_mode=True,
        )
        plan = CareerPlanningEngine(db).build(
            user=user,
            request=request,
            route=IntentRouter.route(request),
            context={
                "account_profile": {
                    "headline": "AI Agent Engineer",
                    "skills": [{"name": "RAG"}],
                    "projects": [{"name": "Agent", "description": "Agent workflow"}],
                },
                "context_summary": {},
                "resume_library": {"resumes": []},
                "resumes": [],
                "saved_jobs": [],
                "user_jobs": [],
                "interviews": [],
                "job_intention": {},
            },
            user_model={"target_roles": ["AI Agent Engineer"], "target_cities": ["上海"], "skills": ["RAG"]},
            memories=[],
            evidence=[],
            tool_results=[],
        )

        self.assertEqual(plan["current_task"]["task_id"], "resume.targeted_version")
        self.assertEqual(plan["persisted_task"]["status"], "done")
        self.assertTrue(plan["persisted_task"]["respected_user_completion"])
        row = db.query(AgentTask).filter_by(task_id="jojo_career_next_action_u1").first()
        self.assertEqual(row.status, "done")

    def test_next_action_sync_failure_does_not_fail_planning(self):
        db = make_db()
        user = make_user(db)
        request = ChatRequest(
            user_id="u1",
            scene_type="career_planning",
            message="帮我找 AI Agent Engineer 工作",
            agent_mode=True,
        )
        engine = CareerPlanningEngine(db)

        with patch.object(engine, "_sync_next_action", side_effect=RuntimeError("db unavailable")):
            plan = engine.build(
                user=user,
                request=request,
                route=IntentRouter.route(request),
                context={
                    "account_profile": {
                        "headline": "AI Agent Engineer",
                        "skills": [{"name": "RAG"}],
                        "projects": [{"name": "Agent", "description": "Agent workflow"}],
                    },
                    "context_summary": {},
                    "resume_library": {"resumes": []},
                    "resumes": [],
                    "saved_jobs": [],
                    "user_jobs": [],
                    "interviews": [],
                    "job_intention": {},
                },
                user_model={"target_roles": ["AI Agent Engineer"], "target_cities": ["上海"], "skills": ["RAG"]},
                memories=[],
                evidence=[],
                tool_results=[],
            )

        self.assertEqual(plan["persisted_task"]["status"], "sync_failed")
        self.assertEqual(plan["current_task"]["task_id"], "resume.targeted_version")

    def test_recommendation_tasks_ignore_cpe_next_action_when_generating_own_tasks(self):
        db = make_db()
        user = make_user(db)
        db.add(AgentTask(
            task_id="jojo_career_next_action_u1",
            user_id=user.id,
            task_type="career_next_action",
            title="生成目标岗位简历版本",
            description="CPE 当前下一步",
            status="open",
            priority="high",
            source="jojo_career_planning_engine",
            metadata_json={"engine": "career_task_graph_v1"},
            created_at=datetime.utcnow(),
            updated_at=datetime.utcnow(),
        ))
        db.commit()

        tasks = RecommendationService(db).ensure_tasks(
            user,
            user_model={"stage": "exploring", "skills": ["Python"], "target_roles": []},
            recommendations=[],
        )

        self.assertEqual(tasks[0]["source"], "jojo_auto")
        self.assertNotEqual(tasks[0]["task_id"], "jojo_career_next_action_u1")


if __name__ == "__main__":
    unittest.main()
