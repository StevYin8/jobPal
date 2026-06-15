import os
import sys
import unittest

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.schemas.chat import ChatRequest  # noqa: E402
from app.services.agent.memory_service import MemoryService  # noqa: E402
from app.services.agent.orchestrator import (  # noqa: E402
    IntentRouter,
    render_agent_prompt_context,
)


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


if __name__ == "__main__":
    unittest.main()
