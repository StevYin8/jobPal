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

from app.schemas.resume import (
    ResumeOptimizeRequest,
    ResumeSectionTuneRequest,
    ResumeTemplateOptimizeRequest,
)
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
        self.model = "qwen3.6-plus"
        self.resume_strongest_model = "qwen3.6-max-preview"
        self.last_kwargs = None

    def optimize_resume(self, **kwargs):
        self.last_kwargs = kwargs
        return (
            {
                "summary": "优化后的摘要",
                "projects": [{"title": "项目A", "content": "内容A"}],
                "skills": ["Python", "FastAPI"],
                "raw_markdown": "# 优化简历\n- 内容",
            },
            {"input_tokens": 10, "output_tokens": 20, "total_tokens": 30, "model_name": "qwen3.6-max-preview"},
        )

    def tune_resume_section(self, **kwargs):
        self.last_kwargs = kwargs
        return (
            {
                "section_key": kwargs["section_key"],
                "optimized_text": "重写后的模块内容",
                "highlights": ["突出结果量化", "压缩冗余表述"],
            },
            {"input_tokens": 12, "output_tokens": 18, "total_tokens": 30, "model_name": "qwen3.6-max-preview"},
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

    async def test_template_optimize_route_passes_template(self):
        request = ResumeTemplateOptimizeRequest(
            resume_text="原始简历",
            target_job_title="产品经理",
            template="互联网结果导向版",
            language="zh",
            tone="professional",
        )
        fake_service = FakeAIService()

        with patch.object(resume_route, "RateLimiter", FakeRateLimiter), patch.object(
            resume_route, "AIService", return_value=fake_service
        ):
            response = await resume_route.optimize_resume_with_template(
                request=request,
                user=DummyUser(user_id=3, is_pro=True),
                db=object(),
            )

        self.assertTrue(response.success)
        self.assertEqual(fake_service.last_kwargs["template"], "互联网结果导向版")
        self.assertEqual(response.data.optimized_resume.summary, "优化后的摘要")

    async def test_section_tune_route_rejects_non_pro_user(self):
        request = ResumeSectionTuneRequest(
            section_key="summary",
            section_content="3 年后端开发经验",
            instruction="强调业务结果",
            context_text="完整简历上下文",
            target_job_title="后端工程师",
            template="professional",
            language="zh",
            tone="professional",
        )

        response = await resume_route.tune_resume_section(
            request=request,
            user=DummyUser(user_id=4, is_pro=False),
            db=None,
        )

        self.assertFalse(response.success)
        self.assertIsNotNone(response.error)
        self.assertEqual(response.error.code, ErrorCode.PERMISSION_DENIED)

    async def test_section_tune_route_returns_tuned_section(self):
        request = ResumeSectionTuneRequest(
            section_key="summary",
            section_content="3 年后端开发经验",
            instruction="强调业务结果",
            context_text="完整简历上下文",
            target_job_title="后端工程师",
            template="professional",
            language="zh",
            tone="professional",
        )
        fake_service = FakeAIService()

        with patch.object(resume_route, "RateLimiter", FakeRateLimiter), patch.object(
            resume_route, "AIService", return_value=fake_service
        ):
            response = await resume_route.tune_resume_section(
                request=request,
                user=DummyUser(user_id=5, is_pro=True),
                db=object(),
            )

        self.assertTrue(response.success)
        self.assertEqual(fake_service.last_kwargs["section_key"], "summary")
        self.assertEqual(fake_service.last_kwargs["instruction"], "强调业务结果")
        self.assertEqual(response.data.tuned_section.section_key, "summary")
        self.assertEqual(response.data.tuned_section.optimized_text, "重写后的模块内容")
        self.assertEqual(response.data.tuned_section.highlights[0], "突出结果量化")


if __name__ == "__main__":
    unittest.main()
