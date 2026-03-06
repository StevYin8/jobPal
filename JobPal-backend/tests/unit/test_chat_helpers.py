import os
import sys
import unittest
import importlib.util

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

CHAT_ROUTE_PATH = os.path.join(PROJECT_ROOT, "app", "api", "routes", "chat.py")
_spec = importlib.util.spec_from_file_location("chat_route_module", CHAT_ROUTE_PATH)
chat_route_module = importlib.util.module_from_spec(_spec)
assert _spec and _spec.loader
_spec.loader.exec_module(chat_route_module)

create_sse_message = chat_route_module.create_sse_message
extract_job_urls = chat_route_module.extract_job_urls
get_system_prompt_with_persona = chat_route_module.get_system_prompt_with_persona


class TestChatHelpers(unittest.TestCase):
    def test_create_sse_message_format(self):
        payload = {"ok": True, "count": 2}
        message = create_sse_message(payload, event="done")

        self.assertTrue(message.startswith("event: done\n"))
        self.assertIn('data: {"ok": true, "count": 2}', message)
        self.assertTrue(message.endswith("\n\n"))

    def test_extract_job_urls_only_returns_supported_job_sites(self):
        text = (
            "看看这个岗位 https://www.zhipin.com/job_detail/abc123.html "
            "还有这个普通链接 https://example.com/page "
            "以及 https://www.linkedin.com/jobs/view/123456"
        )

        urls = extract_job_urls(text)

        self.assertIn("https://www.zhipin.com/job_detail/abc123.html", urls)
        self.assertIn("https://www.linkedin.com/jobs/view/123456", urls)
        self.assertNotIn("https://example.com/page", urls)

    def test_get_system_prompt_with_persona_appends_custom_prompt(self):
        custom_persona = "你要像资深面试官一样回答。"
        system_prompt = get_system_prompt_with_persona(custom_persona)

        self.assertIn(custom_persona, system_prompt)
        self.assertIn("你是 JobPal 的 AI 求职助手", system_prompt)


if __name__ == "__main__":
    unittest.main()
