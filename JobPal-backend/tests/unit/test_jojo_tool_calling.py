import os
import sys
import unittest
from datetime import datetime

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.database import Base  # noqa: E402
from app.models import AiGeneratedArtifact, AiToolApproval, AiToolCall, Job, User, UserJob  # noqa: E402
from app.schemas.chat import ChatRequest  # noqa: E402
from app.services.agent.tool_calling.builtin_tools import build_default_registry  # noqa: E402
from app.services.agent.tool_calling.router import ToolRouter  # noqa: E402
from app.services.agent.tool_calling.schemas import ApprovalStatus, ToolCallStatus, ToolExecutionContext  # noqa: E402
from app.services.agent.tool_calling.tracing import ToolTraceStore  # noqa: E402
from app.services.agent.rag_service import RAGService  # noqa: E402
from app.services.agent.tool_service import ToolService  # noqa: E402


class FakeAIService:
    model = "fake-model"
    resume_strongest_model = "fake-resume-model"
    jd_parse_model = "fake-jd-model"

    def parse_jd(self, jd_text, source=None):
        return (
            {
                "job_title": "AI Agent Engineer",
                "company_name": "JobPal",
                "requirements": ["Python", "RAG"],
                "responsibilities": ["Build agent workflows"],
                "tags": ["Agent", "RAG"],
                "parsed_success": True,
            },
            {"input_tokens": 10, "output_tokens": 8},
        )

    def match_jd(self, resume_text, jd_text, job_title=None, output_language="zh"):
        return (
            {
                "score": 82,
                "level": "high",
                "summary": "匹配度较高",
                "highlights": ["RAG 项目相关"],
                "gaps": ["生产评测经验"],
                "suggestions_for_resume": ["补充工具调用评测指标"],
            },
            {"input_tokens": 20, "output_tokens": 12},
        )

    def match_jd_infer(self, resume_text, job_title=None, company_name=None, location=None, salary=None, output_language="zh"):
        return self.match_jd(resume_text, "", job_title=job_title, output_language=output_language)

    def optimize_resume(self, **kwargs):
        return (
            {"summary": "优化后简介", "raw_markdown": "optimized"},
            {"input_tokens": 30, "output_tokens": 20},
        )


class CountingFakeAIService(FakeAIService):
    def __init__(self):
        self.match_calls = 0

    def match_jd(self, resume_text, jd_text, job_title=None, output_language="zh"):
        self.match_calls += 1
        return super().match_jd(resume_text, jd_text, job_title=job_title, output_language=output_language)

    def match_jd_infer(self, resume_text, job_title=None, company_name=None, location=None, salary=None, output_language="zh"):
        self.match_calls += 1
        return (
            {
                "score": 76,
                "level": "medium",
                "summary": "适合度中等",
                "highlights": ["有 Agent 相关表达空间"],
                "gaps": ["缺少目标岗位 JD"],
                "suggestions_for_resume": ["补充项目指标"],
            },
            {"input_tokens": 18, "output_tokens": 10},
        )


def make_db():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    Base.metadata.create_all(engine)
    return sessionmaker(bind=engine)()


def make_user(db, user_id=1):
    user = User(id=user_id, provider="phone", provider_user_id=f"u{user_id}", phone=f"1380000000{user_id}")
    db.add(user)
    db.commit()
    return user


def make_job(db):
    job = Job(
        id=1001,
        title="AI Agent Engineer",
        company="JobPal",
        city=["上海"],
        description="负责 Agent workflow、RAG、工具调用和评测，要求 Python 和 RAG 经验。",
        skills=["Python", "RAG", "Agent"],
        search_text="AI Agent Engineer Python RAG tools",
        search_quality_score=92,
        source="unit",
        url="https://example.com/jobs/1001",
        url_hash="unit_job_1001",
        is_active=True,
        pub_date=datetime.utcnow(),
    )
    db.add(job)
    db.commit()
    return job


class TestJojoToolCallingEngine(unittest.TestCase):
    def test_registry_exposes_canonical_tools_and_legacy_aliases(self):
        registry = build_default_registry(ai_service=FakeAIService())

        self.assertEqual(registry.get("resume_jd_matcher").spec.name, "job.match_score")
        self.assertEqual(registry.get("job.match_score").spec.name, "job.match_score")
        tool_names = {tool["name"] for tool in registry.list_for_model()}

        self.assertIn("rag.retrieve", tool_names)
        self.assertEqual(registry.get("rag_retriever").spec.name, "rag.retrieve")
        self.assertEqual(registry.get("knowledge_retriever").spec.name, "knowledge.retrieve")
        self.assertEqual(registry.get("rag.search").spec.name, "rag.retrieve")
        self.assertIn("resume.parse", tool_names)
        self.assertIn("job.search", tool_names)
        self.assertIn("application.record_create", tool_names)
        self.assertIn("email.draft_create", tool_names)
        self.assertIn("resume.version_create", tool_names)
        self.assertIn("application.record_list", tool_names)
        self.assertIn("job.save", tool_names)
        self.assertNotIn("mcp.call_remote_tool", tool_names)

    def test_router_validates_arguments_and_persists_failed_call(self):
        db = make_db()
        user = make_user(db)
        router = ToolRouter(build_default_registry(ai_service=FakeAIService()), trace_store=ToolTraceStore(db))

        result = router.create_tool_call(
            ToolExecutionContext(user=user, db=db),
            {"tool_name": "task.create", "arguments": {}},
        )

        self.assertEqual(result.status, ToolCallStatus.VALIDATION_FAILED)
        self.assertEqual(result.error["error_code"], "TOOL_VALIDATION_FAILED")
        row = db.query(AiToolCall).filter_by(id=result.tool_call_id).first()
        self.assertIsNotNone(row)
        self.assertEqual(row.status, ToolCallStatus.VALIDATION_FAILED.value)

    def test_router_executes_job_search_and_records_trace(self):
        db = make_db()
        user = make_user(db)
        make_job(db)
        router = ToolRouter(build_default_registry(ai_service=FakeAIService()), trace_store=ToolTraceStore(db))

        result = router.handle_tool_call(
            ToolExecutionContext(user=user, db=db, conversation_id="conv_1"),
            {"tool_name": "job.search", "arguments": {"query": "AI Agent", "limit": 5}},
        )

        self.assertEqual(result.status, ToolCallStatus.SUCCEEDED)
        self.assertEqual(result.result["matched_jobs"][0]["title"], "AI Agent Engineer")
        row = db.query(AiToolCall).filter_by(id=result.tool_call_id).first()
        self.assertEqual(row.status, ToolCallStatus.SUCCEEDED.value)
        self.assertEqual(row.conversation_id, "conv_1")

    def test_router_executes_rag_retrieve_with_citations_and_acl(self):
        db = make_db()
        user = make_user(db)
        make_job(db)
        router = ToolRouter(build_default_registry(ai_service=FakeAIService()), trace_store=ToolTraceStore(db))
        context = ToolExecutionContext(
            user=user,
            db=db,
            conversation_id="conv_rag",
            agent_context={
                "account_profile": {
                    "headline": "AI Agent Engineer",
                    "skills": [{"name": "Python"}, {"name": "RAG"}],
                    "projects": [{"name": "RAG Agent", "description": "检索增强和工具调用。"}],
                }
            },
        )

        result = router.handle_tool_call(
            context,
            {
                "tool_name": "rag.retrieve",
                "arguments": {
                    "query": "AI Agent RAG 岗位怎么准备",
                    "intent": "career_planning",
                    "knowledge_types": ["job", "skill_knowledge", "user_private"],
                    "limit": 6,
                },
            },
        )

        self.assertEqual(result.status, ToolCallStatus.SUCCEEDED)
        source_types = {item["source_type"] for item in result.result["items"]}
        self.assertIn("job_description", source_types)
        self.assertIn("skill_knowledge", source_types)
        self.assertIn("user_profile", source_types)
        self.assertTrue(result.result["citations"])
        self.assertEqual(result.result["metadata"]["acl"]["private_scope"], "current_user")

    def test_rag_skips_private_sources_without_user_and_reports_budget(self):
        db = make_db()
        make_job(db)
        payload = RAGService(db).retrieve(
            query_text="AI Agent RAG 岗位怎么准备",
            intent="career_planning",
            context={
                "account_profile": {
                    "headline": "AI Agent Engineer",
                    "skills": [{"name": "Python"}, {"name": "RAG"}],
                }
            },
            user=None,
            knowledge_types=["job", "user_private", "memory"],
            limit=4,
            context_budget_chars=1200,
        )

        source_types = {item["source_type"] for item in payload["items"]}
        self.assertIn("job_description", source_types)
        self.assertNotIn("user_profile", source_types)
        self.assertEqual(payload["metadata"]["acl"]["private_scope"], "not_available")
        self.assertGreaterEqual(payload["metadata"]["context_budget"]["selected_count"], 1)
        self.assertTrue(any("已跳过用户私有知识检索" in warning for warning in payload["warnings"]))

    def test_approval_required_tool_waits_until_user_approves(self):
        db = make_db()
        user = make_user(db)
        router = ToolRouter(build_default_registry(ai_service=FakeAIService()), trace_store=ToolTraceStore(db))
        context = ToolExecutionContext(user=user, db=db)

        created = router.create_tool_call(
            context,
            {
                "tool_name": "email.draft_create",
                "arguments": {"subject": "跟进面试", "body": "您好，我想跟进一下进展。"},
            },
        )

        self.assertEqual(created.status, ToolCallStatus.PENDING_APPROVAL)
        approval = db.query(AiToolApproval).filter_by(tool_call_id=created.tool_call_id).first()
        self.assertIsNotNone(approval)
        self.assertEqual(approval.status, ApprovalStatus.PENDING_USER_APPROVAL.value)

        still_pending = router.execute_tool_call(context, created.tool_call_id)
        self.assertEqual(still_pending.status, ToolCallStatus.PENDING_APPROVAL)

        approved = router.approve_tool_call(created.tool_call_id, approved=True, user_note="可以保存草稿")
        self.assertEqual(approved["status"], ApprovalStatus.APPROVED.value)

        executed = router.execute_tool_call(context, created.tool_call_id)
        self.assertEqual(executed.status, ToolCallStatus.SUCCEEDED)
        self.assertEqual(executed.result["draft"]["send_status"], "not_sent")
        artifact = db.query(AiGeneratedArtifact).filter_by(artifact_type="email_draft").first()
        self.assertIsNotNone(artifact)
        self.assertEqual(artifact.title, "跟进面试")

    def test_application_record_requires_approval_and_is_idempotent(self):
        db = make_db()
        user = make_user(db)
        router = ToolRouter(build_default_registry(ai_service=FakeAIService()), trace_store=ToolTraceStore(db))
        context = ToolExecutionContext(user=user, db=db)
        payload = {
            "tool_name": "application.record_create",
            "arguments": {
                "company_name": "JobPal",
                "position": "AI Agent Engineer",
                "status": "applied",
                "job_url": "https://example.com/jobs/1001",
            },
        }

        created = router.create_tool_call(context, payload)
        self.assertEqual(created.status, ToolCallStatus.PENDING_APPROVAL)
        router.approve_tool_call(created.tool_call_id, approved=True)
        executed = router.execute_tool_call(context, created.tool_call_id)

        self.assertEqual(executed.status, ToolCallStatus.SUCCEEDED)
        self.assertEqual(db.query(UserJob).count(), 1)

        created_again = router.create_tool_call(context, payload)
        router.approve_tool_call(created_again.tool_call_id, approved=True)
        executed_again = router.execute_tool_call(context, created_again.tool_call_id)

        self.assertEqual(executed_again.status, ToolCallStatus.SUCCEEDED)
        self.assertEqual(db.query(UserJob).count(), 1)
        self.assertEqual(executed_again.metadata["idempotent_replay_of"], created.tool_call_id)

    def test_tool_service_preserves_legacy_names_with_canonical_metadata(self):
        service = ToolService(ai_service=FakeAIService())
        request = ChatRequest(user_id="u1", message="帮我找 AI Agent Engineer 工作", agent_mode=True)
        evidence = [
            {
                "source_type": "job_description",
                "source_id": "job-1",
                "title": "JobPal - AI Agent Engineer",
                "content": "负责 Agent workflow、RAG、工具调用和评测。",
                "relevance_score": 0.91,
                "metadata": {"company": "JobPal", "skills": ["Python", "RAG"]},
            }
        ]

        results = service.run_tools("career_planning", request, {"account_profile": {}}, evidence)
        by_name = {item["tool_name"]: item for item in results}

        self.assertIn("job_search", by_name)
        self.assertIn("skill_gap_analyzer", by_name)
        self.assertIn("career_path_planner", by_name)
        self.assertEqual(by_name["job_search"]["canonical_tool_name"], "job.search")
        self.assertEqual(by_name["skill_gap_analyzer"]["canonical_tool_name"], "skill.gap_analyze")

    def test_tool_service_reuses_orchestrator_rag_payload(self):
        service = ToolService(ai_service=FakeAIService())
        request = ChatRequest(user_id="u1", message="你觉得我的简历怎么样", agent_mode=True)
        context = {
            "rag_retrieval": {
                "items": [{"source_type": "jojo_memory", "source_id": "mem_1", "title": "目标岗位"}],
                "citations": [{"source_type": "jojo_memory", "source_id": "mem_1"}],
                "knowledge_types": ["memory"],
                "warnings": [],
            }
        }

        results = service.run_tools("general_qa", request, context, [])
        by_name = {item["tool_name"]: item for item in results}

        self.assertEqual(by_name["rag_retriever"]["canonical_tool_name"], "rag.retrieve")
        self.assertIn("复用已完成的 RAG 检索", by_name["rag_retriever"]["summary"])
        self.assertEqual(by_name["rag_retriever"]["output"]["items"][0]["source_id"], "mem_1")

    def test_tool_service_skips_match_model_for_generic_resume_review(self):
        ai_service = CountingFakeAIService()
        service = ToolService(ai_service=ai_service)
        resume_text = "项目经历：网关大模型问答系统，使用 LangChain、RAG 和 Java 做支付网关契约问答，支持字段定位和热线辅助。" * 3
        request = ChatRequest(
            user_id="u1",
            scene_type="resume_optimize",
            message="你觉得我的简历怎么样",
            agent_mode=True,
        )
        context = {"resumes": [{"content": resume_text, "has_content": True, "is_default": True}]}

        results = service.run_tools("resume_diagnosis", request, context, [])
        by_name = {item["tool_name"]: item for item in results}

        self.assertIn("resume_parser", by_name)
        self.assertIn("skill_gap_analyzer", by_name)
        self.assertNotIn("resume_jd_matcher", by_name)
        self.assertNotIn("resume_rewriter", by_name)
        self.assertEqual(ai_service.match_calls, 0)

    def test_tool_service_keeps_match_model_for_explicit_target_role(self):
        ai_service = CountingFakeAIService()
        service = ToolService(ai_service=ai_service)
        resume_text = "项目经历：网关大模型问答系统，使用 LangChain、RAG 和 Java 做支付网关契约问答，支持字段定位和热线辅助。" * 3
        request = ChatRequest(
            user_id="u1",
            scene_type="resume_optimize",
            message="这份简历适合 AI Agent 工程师吗",
            agent_mode=True,
        )
        context = {"resumes": [{"content": resume_text, "has_content": True, "is_default": True}]}

        results = service.run_tools("resume_diagnosis", request, context, [])
        by_name = {item["tool_name"]: item for item in results}

        self.assertIn("resume_jd_matcher", by_name)
        self.assertEqual(ai_service.match_calls, 1)

    def test_tool_service_executes_plan_tools(self):
        service = ToolService(ai_service=FakeAIService())
        request = ChatRequest(user_id="u1", message="帮我研究 JobPal 这个公司", agent_mode=True)
        execution_plan = {
            "steps": [
                {"tool_name": "company_research", "canonical_tool_name": "company.research"},
                {"tool_name": "application_link_extract", "canonical_tool_name": "job.application_link_extract"},
            ]
        }
        evidence = [
            {
                "source_type": "job_description",
                "source_id": "1001",
                "title": "AI Agent Engineer",
                "content": "申请链接 https://example.com/apply/1001",
                "metadata": {"company": "JobPal", "url": "https://example.com/jobs/1001", "job_id": 1001},
            }
        ]

        results = service.run_plan_tools(execution_plan, request, {"account_profile": {}}, evidence)
        by_name = {item["tool_name"]: item for item in results}

        self.assertIn("company_research", by_name)
        self.assertIn("application_link_extract", by_name)
        self.assertEqual(by_name["company_research"]["canonical_tool_name"], "company.research")


if __name__ == "__main__":
    unittest.main()
