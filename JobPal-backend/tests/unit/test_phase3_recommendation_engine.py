import os
import sys
import unittest

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.services.phase3.active_suggestion_engine import (  # noqa: E402
    ActiveSuggestionEngine,
    SuggestionTrigger,
    UserStage,
)
from app.services.phase3.card_template_registry import (  # noqa: E402
    CardTemplateRegistry,
    FormCardData,
    FormField,
    FormFieldOption,
    OfferComparisonCardData,
    OfferComparisonItem,
)


class TestPhase3CardTemplates(unittest.TestCase):
    def test_form_card_supports_all_required_field_types(self):
        card = CardTemplateRegistry.create_form_card(
            FormCardData(
                form_id="job-search-preferences",
                title="补全求职偏好",
                fields=[
                    FormField(
                        field_id="delivery_mode",
                        field_type="radio",
                        label="投递方式",
                        options=[
                            FormFieldOption(label="海投", value="bulk"),
                            FormFieldOption(label="精选", value="focused"),
                        ],
                    ),
                    FormField(
                        field_id="cities",
                        field_type="multi_select",
                        label="目标城市",
                        options=[
                            FormFieldOption(label="上海", value="shanghai"),
                            FormFieldOption(label="深圳", value="shenzhen"),
                        ],
                    ),
                    FormField(
                        field_id="position",
                        field_type="text",
                        label="目标岗位",
                        placeholder="输入岗位名称",
                    ),
                    FormField(
                        field_id="salary_floor",
                        field_type="slider",
                        label="最低月薪",
                        min_value=10,
                        max_value=60,
                        default_value="25",
                    ),
                ],
            )
        )

        field_types = [field["field_type"] for field in card.data["fields"]]
        self.assertEqual(field_types, ["radio", "multi_select", "text", "slider"])
        self.assertEqual(card.card_type.value, "form_card")
        self.assertFalse(card.compact_mode)

    def test_offer_comparison_card_supports_two_or_more_offers(self):
        card = CardTemplateRegistry.create_offer_comparison_card(
            OfferComparisonCardData(
                comparison_id="offers-001",
                offers=[
                    OfferComparisonItem(
                        company_name="A 公司",
                        position="iOS 工程师",
                        salary="30K-40K",
                        location="上海",
                        pros=["薪资更高"],
                        cons=["通勤更远"],
                    ),
                    OfferComparisonItem(
                        company_name="B 公司",
                        position="iOS 工程师",
                        salary="28K-38K",
                        location="远程",
                        pros=["远程灵活"],
                        cons=["平台较小"],
                    ),
                ],
                ai_suggestion="如果优先看重灵活性，B 公司更适合；若优先看总包，A 公司更强。",
            )
        )

        self.assertEqual(card.card_type.value, "offer_comparison_card")
        self.assertEqual(len(card.data["offers"]), 2)
        self.assertEqual(card.data["ai_suggestion"], "如果优先看重灵活性，B 公司更适合；若优先看总包，A 公司更强。")


class TestPhase3RecommendationEngine(unittest.TestCase):
    def test_generate_batch_suggestions_covers_profile_followup_interview_offer(self):
        suggestions = ActiveSuggestionEngine.generate_batch_suggestions(
            stage=UserStage.GOT_OFFER,
            context={
                "offer_count": 2,
                "offers": [
                    {"company_name": "A 公司", "position": "产品经理"},
                    {"company_name": "B 公司", "position": "产品经理"},
                ],
                "profile_missing_fields": ["city", "resume"],
                "stale_application_count": 3,
                "has_resume": False,
                "response_rate": 0.1,
                "last_active_days": 8,
                "new_jobs_count": 5,
                "match_score_avg": 86,
            }
        )

        action_types = {item.action_type for item in suggestions}
        self.assertIn("start_conversation", action_types)
        self.assertIn("complete_profile", action_types)
        self.assertIn("compare_offers", action_types)
        self.assertIn("optimize_resume", action_types)
        self.assertIn("continue_job_hunt", action_types)
        self.assertIn("view_recommendations", action_types)

    def test_generate_batch_suggestions_adds_interview_prep_when_needed(self):
        suggestions = ActiveSuggestionEngine.generate_batch_suggestions(
            stage=UserStage.INTERVIEWING,
            context={
                "interview_count": 1,
                "upcoming_interviews": [
                    {
                        "company_name": "字节跳动",
                        "position": "后端工程师",
                        "interview_date": "2026-03-20 14:00",
                    }
                ],
                "has_resume": True,
            }
        )

        prep_suggestion = next(
            (
                item for item in suggestions
                if item.action_type == "prepare_interview" and item.trigger == SuggestionTrigger.STAGE_CHANGE
            ),
            None
        )
        self.assertIsNotNone(prep_suggestion)
        self.assertEqual(prep_suggestion.trigger, SuggestionTrigger.STAGE_CHANGE)
        self.assertIn("字节跳动", prep_suggestion.title)


if __name__ == "__main__":
    unittest.main()
