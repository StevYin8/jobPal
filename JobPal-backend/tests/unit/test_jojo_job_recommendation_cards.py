from types import SimpleNamespace

from app.schemas.chat import ChatRequest
from app.services.agent.llm_job_recommendation_service import LLMJobRecommendationService
from app.services.agent.response_composer import (
    ResponseComposer,
    deterministic_job_recommendation_answer,
    render_agent_prompt_context,
)
from app.services.agent.tool_calling.builtin_tools import JobSearchTool
from app.services.agent.tool_service import ToolService
from app.services.agent.utils import requested_excluded_job_signatures, requested_recommendation_count
from app.services.job_quality import is_unknown_company


def test_placeholder_company_names_are_not_recommendable():
    assert is_unknown_company("未知公司")
    assert is_unknown_company("未知公司 - 全栈工程师")
    assert is_unknown_company("外企-北京")
    assert is_unknown_company("某公司")
    assert not is_unknown_company("阿里云")


def test_response_composer_only_uses_validated_llm_job_recommendations():
    structured = ResponseComposer.compose(
        intent="job_recommendation",
        evidence=[],
        tool_results=[
            {
                "tool_name": "job_search",
                "status": "success",
                "output": {
                    "matched_jobs": [
                        {"id": 1, "company": "未知公司", "title": "全栈工程师"},
                        {"id": 2, "company": "阿里云", "title": "大模型工程师"},
                        {"id": 22, "company": "阿里云", "title": "AI Agent 架构师"},
                        {"id": 3, "company": "美团", "title": "AI 平台工程师"},
                        {"id": 4, "company": "百度", "title": "LLM 应用工程师"},
                        {"id": 5, "company": "腾讯", "title": "后端工程师"},
                    ]
                },
            }
        ],
        memory_suggestions=[],
        requested_job_count=1,
        job_recommendation_result={
            "status": "success",
            "requested_count": 1,
            "returned_count": 1,
            "candidate_count": 5,
            "requested_city": "北京",
            "recommendations": [
                {
                    "id": 2,
                    "job_id": "2",
                    "company": "阿里云",
                    "title": "大模型工程师",
                    "city": ["北京"],
                    "reason": "和你的大模型工程化经历匹配。",
                    "risk": "需要确认云平台经验深度。",
                    "next_action": "先查看详情并加入跟进。",
                    "evidence": ["候选职位来自 JobPal 职位库"],
                    "rank": 1,
                }
            ],
        },
    )

    card = next(item for item in structured["cards"] if item["type"] == "job_recommendations")
    jobs = card["data"]["matched_jobs"]

    assert [job["company"] for job in jobs] == ["阿里云"]
    assert jobs[0]["reason"] == "和你的大模型工程化经历匹配。"
    assert jobs[0]["risk"] == "需要确认云平台经验深度。"
    assert card["data"]["candidate_count"] == 5


def test_response_composer_does_not_fallback_to_raw_job_search_cards():
    structured = ResponseComposer.compose(
        intent="job_recommendation",
        evidence=[],
        tool_results=[
            {
                "tool_name": "job_search",
                "status": "success",
                "output": {
                    "matched_jobs": [
                        {"id": 1, "company": "高德地图", "title": "AI Agent 后端工程师"},
                    ]
                },
            }
        ],
        memory_suggestions=[],
        requested_job_count=1,
        job_recommendation_result={"status": "failed", "recommendations": []},
    )

    assert not [item for item in structured["cards"] if item["type"] == "job_recommendations"]


def test_requested_recommendation_count_respects_explicit_one_job_request():
    request = ChatRequest(
        user_id="u1",
        message="只推荐一个北京的 AI Agent 相关岗位",
        agent_mode=True,
    )

    assert requested_recommendation_count(request) == 1
    assert requested_recommendation_count("推荐几个北京的 AI Agent 相关岗位") == 3
    assert requested_recommendation_count("给我 2 个后端岗位") == 2


def test_tool_service_passes_requested_recommendation_count_to_job_search():
    request = ChatRequest(
        user_id="u1",
        message="推荐一个北京的 AI Agent 相关岗位",
        agent_mode=True,
    )
    service = ToolService(ai_service=object())
    calls = service._tool_requests_for_intent("job_recommendation", request, {}, [])
    job_search = next(call for call in calls if call["tool_name"] == "job.search")

    assert job_search["arguments"]["limit"] == 8
    assert job_search["arguments"]["city"] == "北京"


def test_tool_service_passes_excluded_job_ids_to_job_search():
    request = ChatRequest(
        user_id="u1",
        message="再推荐几个北京的 AI Agent 相关岗位",
        agent_mode=True,
        agent_options={"exclude_job_ids": ["1", 2, "2", ""]},
    )
    service = ToolService(ai_service=object())
    calls = service._tool_requests_for_intent("job_recommendation", request, {}, [])
    job_search = next(call for call in calls if call["tool_name"] == "job.search")

    assert job_search["arguments"]["exclude_job_ids"] == ["1", "2"]


def test_tool_service_extracts_previous_job_signatures_from_history_for_more_requests():
    request = ChatRequest(
        user_id="u1",
        message="再推荐几个北京的 AI Agent 相关岗位",
        agent_mode=True,
        history=[
            {
                "role": "assistant",
                "content": (
                    "我从 JobPal 职位库筛出 3 个真实岗位。\n\n"
                    "【已推荐职位清单】\n"
                    "1. 高德地图 - 高德-AI AGENT 应用后端工程师-AI 专项 · 北京\n"
                    "2. 通义实验室 - 通义实验室-大模型Post-training算法工程师-通义千问 · 北京, 杭州, 上海\n"
                ),
            }
        ],
    )
    service = ToolService(ai_service=object())
    calls = service._tool_requests_for_intent("job_recommendation", request, {}, [])
    job_search = next(call for call in calls if call["tool_name"] == "job.search")

    assert requested_excluded_job_signatures(request) == [
        "高德地图::高德-aiagent应用后端工程师-ai专项",
        "通义实验室::通义实验室-大模型post-training算法工程师-通义千问",
    ]
    assert job_search["arguments"]["exclude_job_signatures"] == requested_excluded_job_signatures(request)


class FakeRecommendationAI:
    def _call_model(self, system_prompt, user_prompt, temperature=0.7, model=None):
        return (
            '{"recommendations":[{"job_id":"1","rank":1,"reason":"Agent 场景匹配。","risk":"需要确认后端复杂度。","next_action":"查看详情后加入跟进。","evidence":["用户要求北京 AI Agent"]}],"warnings":[]}',
            {"total_tokens": 42},
        )

    def _parse_json_response(self, text):
        import json
        return json.loads(text)


def test_llm_job_recommendation_service_validates_candidate_pool_city_and_count():
    request = ChatRequest(
        user_id="u1",
        message="只推荐一个北京的 AI Agent 相关岗位",
        agent_mode=True,
    )
    service = LLMJobRecommendationService(ai_service=FakeRecommendationAI())
    result = service.recommend(
        intent="job_recommendation",
        request=request,
        tool_results=[
            {
                "tool_name": "job_search",
                "status": "success",
                "output": {
                    "matched_jobs": [
                        {"id": 1, "company": "高德地图", "title": "AI Agent 后端工程师", "city": ["北京"]},
                        {"id": 2, "company": "Atlas Cloud", "title": "推理工程师", "city": ["上海"]},
                    ]
                },
            }
        ],
        profile_context={},
        resume_context=[],
        user_model={},
        memory_plan={},
        requested_count=1,
    )

    assert result["status"] == "success"
    assert result["returned_count"] == 1
    assert result["recommendations"][0]["company"] == "高德地图"
    assert result["recommendations"][0]["reason"] == "Agent 场景匹配。"


class FakeExcludedThenFreshRecommendationAI:
    def _call_model(self, system_prompt, user_prompt, temperature=0.7, model=None):
        return (
            '{"recommendations":['
            '{"job_id":"1","rank":1,"reason":"旧岗位。","risk":"","next_action":"","evidence":[]},'
            '{"job_id":"2","rank":2,"reason":"新岗位。","risk":"确认方向。","next_action":"查看详情。","evidence":["续推排除已展示岗位"]}'
            '],"warnings":[]}',
            {"total_tokens": 42},
        )

    def _parse_json_response(self, text):
        import json
        return json.loads(text)


def test_llm_job_recommendation_service_excludes_previously_recommended_jobs():
    request = ChatRequest(
        user_id="u1",
        message="再推荐几个北京的 AI Agent 相关岗位",
        agent_mode=True,
        agent_options={"exclude_job_ids": ["1"]},
    )
    service = LLMJobRecommendationService(ai_service=FakeExcludedThenFreshRecommendationAI())
    result = service.recommend(
        intent="job_recommendation",
        request=request,
        tool_results=[
            {
                "tool_name": "job_search",
                "status": "success",
                "output": {
                    "matched_jobs": [
                        {"id": 1, "company": "高德地图", "title": "AI Agent 后端工程师", "city": ["北京"]},
                        {"id": 2, "company": "Atlas Cloud", "title": "推理框架工程师", "city": ["北京"]},
                    ]
                },
            }
        ],
        profile_context={},
        resume_context=[],
        user_model={},
        memory_plan={},
        requested_count=1,
    )

    assert result["returned_count"] == 1
    assert result["recommendations"][0]["job_id"] == "2"
    assert result["recommendations"][0]["company"] == "Atlas Cloud"
    assert result["excluded_job_ids"] == ["1"]


def test_llm_job_recommendation_service_excludes_previously_recommended_signature_without_id():
    request = ChatRequest(
        user_id="u1",
        message="再推荐几个北京的 AI Agent 相关岗位",
        agent_mode=True,
        agent_options={
            "exclude_job_signatures": [
                {"company": "高德地图", "title": "AI Agent 后端工程师"},
            ],
        },
    )
    service = LLMJobRecommendationService(ai_service=FakeExcludedThenFreshRecommendationAI())
    result = service.recommend(
        intent="job_recommendation",
        request=request,
        tool_results=[
            {
                "tool_name": "job_search",
                "status": "success",
                "output": {
                    "matched_jobs": [
                        {"id": 1, "company": "高德地图", "title": "AI Agent 后端工程师", "city": ["北京"]},
                        {"id": 2, "company": "Atlas Cloud", "title": "推理框架工程师", "city": ["北京"]},
                    ]
                },
            }
        ],
        profile_context={},
        resume_context=[],
        user_model={},
        memory_plan={},
        requested_count=1,
    )

    assert result["returned_count"] == 1
    assert result["recommendations"][0]["job_id"] == "2"
    assert result["excluded_job_signatures"] == ["高德地图::aiagent后端工程师"]


def test_agent_prompt_for_job_cards_requires_fixed_count_and_no_action_blocks():
    prompt = render_agent_prompt_context({
        "intent": {"intent": "job_recommendation", "confidence": 0.9, "required_context": []},
        "structured_response": {
            "cards": [
                {
                    "type": "job_recommendations",
                    "data": {
                        "matched_jobs": [
                            {"job_id": 1, "company": "高德地图", "title": "AI Agent 后端工程师"}
                        ]
                    },
                }
            ]
        },
    })

    assert "已校验岗位推荐 JSON" in prompt
    assert "不要重新生成岗位列表" in prompt
    assert "不要输出 <<<ACTION:ADD_JOB>>>" in prompt


def test_deterministic_job_recommendation_answer_uses_structured_card_count():
    answer = deterministic_job_recommendation_answer({
        "structured_response": {
            "cards": [
                {
                    "type": "job_recommendations",
                    "data": {
                        "returned_count": 3,
                        "matched_jobs": [
                            {
                                "job_id": "1",
                                "company": "高德地图",
                                "title": "AI Agent 应用后端工程师",
                                "city": ["北京"],
                                "reason": "Java/Python 和 RAG 工程经验匹配。",
                                "risk": "需要确认分布式系统深度。",
                            },
                            {"job_id": "2", "company": "Atlas Cloud", "title": "大模型推理框架工程师"},
                            {"job_id": "3", "company": "通义实验室", "title": "Post-training 算法工程师"},
                        ],
                    },
                }
            ]
        }
    })

    assert answer is not None
    assert "筛出 3 个真实岗位" in answer
    assert "首推：高德地图 - AI Agent 应用后端工程师 · 北京" in answer
    assert "筛选了 1 个" not in answer


def test_job_search_ranking_prioritizes_explicit_company_keyword_and_dedupes_companies():
    tool = JobSearchTool(ai_service=object())
    rows = [
        SimpleNamespace(company="PureblueAI", title="初中级数据采集工程师", search_text="AI 北京", description="", skills=[], tags=[], search_quality_score=92, pub_date=None, created_at=None),
        SimpleNamespace(company="阿里云", title="阿里云智能-大模型商业技术工程师", search_text="AI 大模型 北京", description="", skills=[], tags=[], search_quality_score=68, pub_date=None, created_at=None),
        SimpleNamespace(company="阿里云", title="阿里云智能-AI Agent 解决方案架构师", search_text="AI Agent 北京", description="", skills=[], tags=[], search_quality_score=68, pub_date=None, created_at=None),
        SimpleNamespace(company="Atlas Cloud", title="大模型推理框架工程师", search_text="大模型 北京", description="", skills=[], tags=[], search_quality_score=84, pub_date=None, created_at=None),
    ]

    rows.sort(
        key=lambda row: (
            tool._query_relevance_score(row, ["阿里云", "AI", "大模型", "北京"]),
            float(row.search_quality_score or 0),
        ),
        reverse=True,
    )
    selected = tool._unique_company_rows(rows, 3)

    assert selected[0].company == "阿里云"
    assert [row.company for row in selected].count("阿里云") == 1
    assert len(selected) == 3


def test_job_search_filters_excluded_company_title_signatures():
    tool = JobSearchTool(ai_service=object())
    rows = [
        SimpleNamespace(id=1, company="高德地图", title="AI Agent 后端工程师"),
        SimpleNamespace(id=2, company="Atlas Cloud", title="大模型推理框架工程师"),
    ]

    filtered = tool._filter_excluded_rows(rows, set(), {"高德地图::aiagent后端工程师"})

    assert [row.id for row in filtered] == [2]


def test_job_search_keywords_drop_prompt_noise_but_keep_ai_terms():
    tool = JobSearchTool(ai_service=object())

    keywords = tool._search_keywords("推荐几个真实的 AI 大模型应用相关岗位（北京）", "北京")

    assert "推荐几个真实的" not in keywords
    assert "北京" not in keywords
    assert "ai" in keywords
    assert "大模型" in keywords
    assert "应用" in keywords
