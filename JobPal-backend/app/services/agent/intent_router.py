"""Intent routing for jojo agent."""
from typing import Any, Dict

from app.schemas.chat import ChatRequest


AGENT_INTENTS = {
    "small_talk",
    "career_planning",
    "resume_diagnosis",
    "jd_matching",
    "interview_prep",
    "star_answer",
    "offer_analysis",
    "job_recommendation",
    "job_search",
    "general_qa",
    "memory_update",
    "task_followup",
}

LIGHTWEIGHT_CHAT_NORMALIZED = {
    "hi",
    "hello",
    "hey",
    "你好",
    "您好",
    "哈喽",
    "嗨",
    "在吗",
    "在不在",
    "早",
    "早上好",
    "上午好",
    "中午好",
    "下午好",
    "晚上好",
    "谢谢",
    "谢谢你",
    "感谢",
    "多谢",
    "好的",
    "好",
    "ok",
    "okay",
    "收到",
    "明白",
    "懂了",
}


def _normalize_lightweight_text(value: str) -> str:
    return "".join(ch for ch in (value or "").strip().lower() if ch.isalnum() or "\u4e00" <= ch <= "\u9fff")


class IntentRouter:
    """Rule-first intent router for low-latency agent setup."""

    @staticmethod
    def is_lightweight_chat(request: ChatRequest) -> bool:
        normalized = _normalize_lightweight_text(request.message or "")
        if not normalized or len(normalized) > 12:
            return False
        return normalized in LIGHTWEIGHT_CHAT_NORMALIZED

    @staticmethod
    def route(request: ChatRequest) -> Dict[str, Any]:
        text = f"{request.scene_type or ''} {request.message or ''}".lower()
        has_job_term = any(word in text for word in ["岗位", "职位", "job", "jd", "机会", "招聘"])
        has_recommend_term = any(word in text for word in ["推荐", "找", "搜索", "有哪些", "投哪些", "投递哪些", "看看"])

        if IntentRouter.is_lightweight_chat(request):
            intent = "small_talk"
        elif any(word in text for word in ["记住", "以后都", "不要再推荐", "忘记"]):
            intent = "memory_update"
        elif any(word in text for word in ["下一步", "待办", "任务", "进度", "卡在哪", "继续推进"]):
            intent = "task_followup"
        elif any(word in text for word in ["offer", "录用", "薪资包", "总包", "谈薪", "接不接"]):
            intent = "offer_analysis"
        elif request.scene_type == "interview_prep" or any(word in text for word in ["面试", "star", "行为题", "追问"]):
            intent = "star_answer" if "star" in text else "interview_prep"
        elif has_job_term and has_recommend_term:
            intent = "job_recommendation"
        elif any(word in text for word in ["匹配", "适不适合", "jd", "这个岗位", "值得投"]):
            intent = "jd_matching"
        elif request.scene_type == "resume_optimize" or any(word in text for word in ["简历", "改写", "优化", "诊断"]):
            intent = "resume_diagnosis"
        elif any(word in text for word in ["规划", "方向", "职业", "转 ai", "秋招方向", "主攻", "找工作", "求职"]):
            intent = "career_planning"
        elif any(word in text for word in ["推荐岗位", "找岗位", "搜索", "投哪些", "有哪些岗位", "投递哪些"]):
            intent = "job_recommendation"
        elif request.scene_type == "job_analysis":
            intent = "jd_matching"
        else:
            intent = "general_qa"

        tools_by_intent = {
            "small_talk": [],
            "career_planning": ["rag_retriever", "memory_reader", "job_search", "skill_gap_analyzer", "career_path_planner"],
            "resume_diagnosis": ["rag_retriever", "resume_parser", "jd_parser", "resume_jd_matcher", "resume_rewriter"],
            "jd_matching": ["rag_retriever", "resume_parser", "jd_parser", "resume_jd_matcher", "skill_gap_analyzer"],
            "interview_prep": ["rag_retriever", "resume_parser", "jd_parser", "interview_question_generator", "star_answer_generator"],
            "star_answer": ["resume_parser", "star_answer_generator"],
            "offer_analysis": ["memory_reader", "offer_analyzer"],
            "job_recommendation": ["rag_retriever", "memory_reader", "job_search", "skill_gap_analyzer"],
            "job_search": ["rag_retriever", "job_search"],
            "memory_update": ["memory_reader", "memory_writer"],
            "task_followup": ["rag_retriever", "memory_reader"],
            "general_qa": ["rag_retriever", "memory_reader"],
        }
        required_context_by_intent = {
            "small_talk": [],
            "career_planning": ["profile", "resume", "preferences", "jobs", "memory"],
            "resume_diagnosis": ["resume", "target_job", "memory"],
            "jd_matching": ["resume", "target_job", "jobs", "memory"],
            "interview_prep": ["resume", "target_job", "interviews", "memory"],
            "star_answer": ["resume", "project_experience"],
            "offer_analysis": ["preferences", "goal", "offers", "memory"],
            "job_recommendation": ["preferences", "resume", "jobs", "memory"],
            "job_search": ["preferences", "jobs"],
            "memory_update": ["memory"],
            "task_followup": ["history", "memory"],
            "general_qa": ["memory"],
        }

        return {
            "intent": intent,
            "confidence": 0.96 if intent == "small_talk" else (0.86 if intent != "general_qa" else 0.62),
            "required_context": required_context_by_intent.get(intent, ["memory"]),
            "requires_retrieval": intent
            in {"career_planning", "resume_diagnosis", "jd_matching", "interview_prep", "job_recommendation", "job_search"},
            "requires_tools": tools_by_intent.get(intent, ["memory_reader"]),
        }
