import os
import sys
import unittest
import importlib.util
from types import SimpleNamespace
from unittest.mock import patch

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
render_context_summary = chat_route_module.render_context_summary
build_scene_context = chat_route_module.build_scene_context
stage_strategy_hint = chat_route_module.stage_strategy_hint
stream_chat_response = chat_route_module.stream_chat_response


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
        self.assertIn("阶段一交互规则", system_prompt)

    def test_render_context_summary_condenses_stage_and_job_intent(self):
        context_json = """
        {
          "profile": {
            "userStage": "已投递",
            "responseStyle": "简短",
            "preferredPersona": "consultant_pro",
            "jobIntent": {
              "position": "产品经理",
              "cities": ["上海", "远程"],
              "salaryMin": 25,
              "salaryMax": 35,
              "workType": "全职",
              "remoteAcceptable": true
            }
          },
          "recentSearch": {
            "query": "产品经理 上海",
            "city": "上海",
            "remote": true,
            "resultCount": 2
          },
          "mentionedHints": {
            "position": "产品经理",
            "city": "上海"
          },
          "defaultResume": {
            "name": "产品经理-2026.pdf"
          },
          "jobsByStatus": {
            "已投递": 3,
            "面试中": 1
          }
        }
        """

        summary = render_context_summary(context_json)

        self.assertIn("当前求职阶段：已投递", summary)
        self.assertIn("当前阶段优先策略：优先帮助用户继续补投、跟进进展、提升简历响应率。", summary)
        self.assertIn("已知求职意向：目标岗位=产品经理；目标城市=上海,远程；期望薪资=25-35K；工作类型=全职；接受远程", summary)
        self.assertIn("最近一次搜索：query=产品经理 上海；city=上海；remote=1；result_count=2", summary)
        self.assertIn("已有默认简历：产品经理-2026.pdf", summary)
        self.assertIn("避免重复追问", summary)

    def test_build_scene_context_returns_plain_text_hint(self):
        scene_prompt = build_scene_context("interview_prep")

        self.assertTrue(scene_prompt.startswith("【当前场景】"))
        self.assertIn("用户希望准备面试", scene_prompt)
        self.assertNotIn("**", scene_prompt)

    def test_stream_chat_response_disables_thinking(self):
        captured_kwargs = {}

        def fake_generation_call(**kwargs):
            captured_kwargs.update(kwargs)
            yield SimpleNamespace(
                status_code=200,
                output=SimpleNamespace(
                    choices=[
                        SimpleNamespace(
                            message=SimpleNamespace(content="好的"),
                            finish_reason="stop",
                        )
                    ]
                ),
                usage=SimpleNamespace(input_tokens=3, output_tokens=2),
            )

        with patch.object(chat_route_module.Generation, "call", side_effect=fake_generation_call):
            chunks = list(stream_chat_response([{"role": "user", "content": "hi"}], "qwen3.6-plus"))

        self.assertEqual(captured_kwargs["model"], "qwen3.6-plus")
        self.assertIs(captured_kwargs["enable_thinking"], False)
        self.assertEqual(chunks[0]["content"], "好的")


class TestPhaseOneRequirements(unittest.TestCase):
    """阶段一核心需求验证测试"""

    def test_short_reply_constraint_in_prompt(self):
        """FR-1: 验证短回复约束存在于 Prompt 中"""
        system_prompt = get_system_prompt_with_persona(None)
        
        # 验证引导类回复约束
        self.assertIn("引导类回复默认尽量控制在 15 字以内", system_prompt)
        # 验证确认类回复约束
        self.assertIn("确认类回复尽量控制在 30 字以内", system_prompt)
        # 验证结果优先原则
        self.assertIn("结果类优先给简短结论", system_prompt)

    def test_single_question_constraint_in_prompt(self):
        """FR-3: 验证单轮追问约束存在于 Prompt 中"""
        system_prompt = get_system_prompt_with_persona(None)
        
        # 验证一次只追问一个关键问题
        self.assertIn("只追问 1 个关键问题", system_prompt)
        # 验证不重复追问已有信息
        self.assertIn("不要重复追问", system_prompt)

    def test_context_summary_avoids_duplicate_questions(self):
        """FR-3: 验证上下文摘要会提示不要重复追问"""
        context_json = """
        {
          "profile": {
            "userStage": "刚开始找工作",
            "jobIntent": {
              "position": "产品经理",
              "cities": ["杭州"]
            }
          }
        }
        """
        summary = render_context_summary(context_json)
        
        # 验证已知求职意向被正确识别
        self.assertIn("目标岗位=产品经理", summary)
        self.assertIn("目标城市=杭州", summary)
        # 验证提示不要重复追问
        self.assertIn("已知求职意向除非用户主动修改，否则不要重复追问", summary)

    def test_stage_strategy_hints(self):
        """FR-3: 验证阶段策略提示正确生成"""
        # 刚开始找工作阶段
        hint1 = stage_strategy_hint("刚开始找工作")
        self.assertIn("明确岗位/城市", hint1)
        
        # 已投递阶段
        hint2 = stage_strategy_hint("已投递")
        self.assertIn("跟进进展", hint2)
        
        # 面试中阶段
        hint3 = stage_strategy_hint("面试中")
        self.assertIn("准备面试", hint3)
        
        # 已拿Offer阶段
        hint4 = stage_strategy_hint("已拿 Offer")
        self.assertIn("Offer 对比", hint4)

    def test_task_priority_in_prompt(self):
        """FR-2: 验证任务优先原则存在于 Prompt 中"""
        system_prompt = get_system_prompt_with_persona(None)
        
        # 验证任务识别规则
        self.assertIn("先判断用户是在提问，还是在给你下达任务", system_prompt)
        # 验证任务优先原则
        self.assertIn("用户在下达任务时，优先给结果、动作或下一步", system_prompt)

    def test_scene_context_for_resume_optimize(self):
        """FR-5: 验证简历优化场景上下文"""
        scene_prompt = build_scene_context("resume_optimize")
        
        self.assertIn("优化简历", scene_prompt)
        self.assertIn("可执行修改建议", scene_prompt)

    def test_scene_context_for_interview_prep(self):
        """FR-4: 验证面试准备场景上下文"""
        scene_prompt = build_scene_context("interview_prep")
        
        self.assertIn("准备面试", scene_prompt)
        self.assertIn("高频问题", scene_prompt)


if __name__ == "__main__":
    unittest.main()
