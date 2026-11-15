import os
import sys
import unittest
from types import SimpleNamespace
from unittest.mock import patch

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.services.rate_limiter import RateLimiter, settings


class TestRateLimiterModelSelection(unittest.TestCase):
    def test_pro_general_chat_uses_low_latency_chat_model(self):
        user = SimpleNamespace(id=1, is_pro=True, pro_expire_at=None, pro_type="lifetime")
        limiter = RateLimiter(db=None)

        with patch.object(limiter, "get_requests_per_minute", return_value=0):
            model, blocked = limiter.select_model_for_user(user, task_type="general")

        self.assertEqual(model, settings.ai_chat_model)
        self.assertEqual(model, "qwen3.6-plus")
        self.assertFalse(blocked)

    def test_pro_resume_optimize_still_uses_primary_model(self):
        user = SimpleNamespace(id=1, is_pro=True, pro_expire_at=None, pro_type="lifetime")
        limiter = RateLimiter(db=None)

        with patch.object(limiter, "get_requests_per_minute", return_value=0), \
             patch.object(limiter, "get_daily_cost", return_value=0.0), \
             patch.object(limiter, "get_monthly_usage", return_value={"total_cost": 0.0}):
            model, blocked = limiter.select_model_for_user(user, task_type="resume_optimize")

        self.assertEqual(model, settings.ai_model_pro_primary)
        self.assertEqual(model, "qwen3.6-max-preview")
        self.assertFalse(blocked)


if __name__ == "__main__":
    unittest.main()
