import os
import sys
import unittest
import importlib.util
from unittest.mock import patch

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

RESUME_ROUTE_PATH = os.path.join(PROJECT_ROOT, "app", "api", "routes", "resume.py")
_spec = importlib.util.spec_from_file_location("resume_route_module", RESUME_ROUTE_PATH)
resume_route = importlib.util.module_from_spec(_spec)
assert _spec and _spec.loader
_spec.loader.exec_module(resume_route)

from app.schemas.resume import ResumeOptimizeRequest
from app.schemas.common import ErrorCode


class DummyUser:
    def __init__(self, user_id: int, is_pro: bool):
        self.id = user_id
        self.is_pro = is_pro


class FakeRateLimiter:
    def __init__(self, _db):
        pass

    def check_limit(self, _user):
        return None

    def log_ai_call(self, **_kwargs):
        return None


class FakeAIService:
    def __init__(self):
        self.model = "qwen-plus"
        self.resume_strongest_model = "qwen-max-latest"

    def optimize_resume(self, **_kwargs):
        return (
            {
                "summary": "优化后的摘要",
                "projects": [{"title": "项目A", "content": "内容A"}],
                "skills": ["Python", "FastAPI"],
                "raw_markdown": "# 优化简历\n- 内容",
            },
            {"input_tokens": 10, "output_tokens": 20, "total_tokens": 30, "model_name": "qwen-max-latest"},
        )


class TestResumeOptimizeRoute(unittest.IsolatedAsyncioTestCase):
    async def test_non_pro_user_is_rejected(self):
        request = ResumeOptimizeRequest(
            resume_text="原始简历",
            target_job_title="后端开发",
            target_jd_text="Python, FastAPI",
            language="zh",
            tone="professional",
            sections=None,
        )

        response = await resume_route.optimize_resume(
            request=request,
            user=DummyUser(user_id=1, is_pro=False),
            db=None,
        )

        self.assertFalse(response.success)
        self.assertIsNotNone(response.error)
        self.assertEqual(response.error.code, ErrorCode.PERMISSION_DENIED)

    async def test_pro_user_success_response_shape(self):
        request = ResumeOptimizeRequest(
            resume_text="原始简历",
            target_job_title="后端开发",
            target_jd_text="Python, FastAPI",
            language="zh",
            tone="professional",
            sections=None,
        )

        with patch.object(resume_route, "RateLimiter", FakeRateLimiter), patch.object(
            resume_route, "AIService", FakeAIService
        ):
            response = await resume_route.optimize_resume(
                request=request,
                user=DummyUser(user_id=2, is_pro=True),
                db=object(),
            )

        self.assertTrue(response.success)
        self.assertIsNotNone(response.data)
        self.assertIsNotNone(response.data.optimized_resume)
        self.assertEqual(response.data.optimized_resume.summary, "优化后的摘要")
        self.assertEqual(len(response.data.optimized_resume.projects or []), 1)


if __name__ == "__main__":
    unittest.main()
