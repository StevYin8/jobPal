"""Plan construction for jojo agent."""
from typing import Any, Dict, List


class AgentPlanner:
    @staticmethod
    def plan(intent: str, tools: List[str]) -> List[Dict[str, Any]]:
        descriptions = {
            "understand_task": "识别用户目标和任务类型",
            "load_context": "读取用户简历、求职偏好、岗位和面试上下文",
            "plan_career_tasks": "生成职业任务图并选择当前下一步",
            "retrieve_evidence": "检索相关岗位、知识库和历史记忆",
            "execute_tools": "执行匹配、技能差距、面试题或规划工具",
            "compose_answer": "生成结构化结论、证据和下一步行动",
            "update_memory": "系统判断并更新长期记忆",
        }
        actions = ["understand_task", "load_context"]
        if intent in {
            "career_planning",
            "resume_diagnosis",
            "jd_matching",
            "interview_prep",
            "star_answer",
            "offer_analysis",
            "job_recommendation",
            "job_search",
            "task_followup",
        }:
            actions.append("plan_career_tasks")
        if intent in {"career_planning", "resume_diagnosis", "jd_matching", "interview_prep", "job_recommendation", "job_search"}:
            actions.append("retrieve_evidence")
        if tools:
            actions.append("execute_tools")
        actions.extend(["compose_answer", "update_memory"])
        return [
            {
                "step": index,
                "action": action,
                "description": descriptions[action],
                "status": "completed",
            }
            for index, action in enumerate(actions, 1)
        ]
